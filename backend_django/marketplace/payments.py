"""QPay Merchant V2. Credentials stay on the server, separately per organization.

Reference: https://developer.qpay.mn/mn/docs/merchant?version=2.0.0
"""
import base64
import hashlib
import json
import time
from decimal import Decimal, InvalidOperation
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from django.conf import settings
from django.core.cache import cache
from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import APIException, ValidationError

from .models import Order, QPayInvoice


class PaymentUnavailable(APIException):
    status_code = 503
    default_detail = 'QPay үйлчилгээтэй холбогдож чадсангүй. Дахин оролдох эсвэл байгууллагатай холбогдоно уу.'


def platform_merchant_config():
    config = settings.QPAY_PLATFORM_MERCHANT
    if not isinstance(config, dict) or not all(isinstance(config.get(key), str) and config[key].strip() for key in ['client_id', 'client_secret', 'invoice_code']):
        raise PaymentUnavailable('Платформын VIP төлбөрийн QPay дансыг серверт тохируулаагүй байна.')
    return config


def platform_payment_ready():
    try:
        platform_merchant_config()
        return settings.QPAY_CALLBACK_BASE_URL.startswith('https://')
    except PaymentUnavailable:
        return False


def merchant_config(organization_id):
    config = settings.QPAY_MERCHANTS.get(str(organization_id), {}) if isinstance(settings.QPAY_MERCHANTS, dict) else {}
    if not isinstance(config, dict) or not all(isinstance(config.get(key), str) and config[key].strip() for key in ['client_id', 'client_secret', 'invoice_code']):
        raise PaymentUnavailable('Энэ байгууллагын QPay холболт хараахан идэвхжээгүй байна. Байгууллагатай холбогдоно уу.')
    return config


def payment_ready(organization_id):
    try:
        merchant_config(organization_id)
        return bool(settings.QPAY_CALLBACK_BASE_URL)
    except PaymentUnavailable:
        return False


class QPayClient:
    def __init__(self, organization_id=None, *, platform=False):
        self.config = platform_merchant_config() if platform else merchant_config(organization_id)
        self.base = settings.QPAY_API_BASE_URL.rstrip('/')
        if self.base not in ['https://merchant.qpay.mn', 'https://merchant-sandbox.qpay.mn']:
            raise PaymentUnavailable('QPay серверийн хаягийн тохиргоо буруу байна.')
        self.fingerprint = hashlib.sha256((self.base + self.config['client_id'] + self.config['invoice_code']).encode()).hexdigest()
        self.cache_key = 'qpay-token-' + self.fingerprint

    def _http(self, method, path, body=None, authorization=None):
        headers = {'Content-Type': 'application/json', 'Accept': 'application/json'}
        if authorization:
            headers['Authorization'] = authorization
        data = json.dumps(body).encode('utf-8') if body is not None else None
        request = Request(self.base + path, data=data, headers=headers, method=method)
        with urlopen(request, timeout=12) as response:
            raw = response.read()
            return json.loads(raw) if raw else {}

    def token(self):
        token = cache.get(self.cache_key)
        if token:
            return token
        basic = base64.b64encode(f"{self.config['client_id']}:{self.config['client_secret']}".encode()).decode()
        try:
            payload = self._http('POST', '/v2/auth/token', authorization='Basic ' + basic)
            token = payload['access_token']
            # QPay expires_in is a Unix timestamp, not a number of seconds.
            ttl = max(1, int(payload.get('expires_in', time.time() + 60)) - int(time.time()) - 30)
            cache.set(self.cache_key, token, timeout=ttl)
            return token
        except (HTTPError, URLError, TimeoutError, ValueError, KeyError, TypeError):
            raise PaymentUnavailable() from None

    def request(self, method, path, body=None):
        for attempt in range(2):
            try:
                return self._http(method, path, body, 'Bearer ' + self.token())
            except HTTPError as error:
                if error.code in [401, 403] and attempt == 0:
                    cache.delete(self.cache_key)
                    continue
                raise PaymentUnavailable() from None
            except (URLError, TimeoutError, ValueError, KeyError, TypeError):
                raise PaymentUnavailable() from None
        raise PaymentUnavailable()


def create_invoice(order):
    # Persist the idempotency key before the external request. A timeout must
    # not roll it back and generate a second sender number on retry.
    QPayInvoice.objects.get_or_create(order=order)
    return _create_invoice_locked(order)


@transaction.atomic
def _create_invoice_locked(order):
    order = Order.objects.select_for_update().get(pk=order.pk)
    if order.status == 'cancelled':
        raise ValidationError('Цуцалсан захиалгын төлбөр төлөх боломжгүй.')
    client = QPayClient(order.organization_id)
    callback_base = settings.QPAY_CALLBACK_BASE_URL.rstrip('/')
    if not callback_base.startswith('https://'):
        raise PaymentUnavailable('QPay callback-ийн нийтийн HTTPS хаягийг серверт тохируулна уу.')
    invoice, _ = QPayInvoice.objects.get_or_create(order=order)
    if invoice.client_fingerprint and invoice.client_fingerprint != client.fingerprint:
        raise PaymentUnavailable('Байгууллагын төлбөрийн тохиргоо өөрчлөгдсөн байна. Байгууллагатай холбогдоно уу.')
    if invoice.invoice_id:
        return invoice
    # Stable sender number: retries do not silently create a second invoice.
    payload = client.request('POST', '/v2/invoice', {
        'invoice_code': client.config['invoice_code'],
        'sender_invoice_no': f'HW-{order.pk}-{invoice.callback_token.hex[:8]}',
        'invoice_receiver_code': str(order.customer_id),
        'invoice_description': f'HaanaVe HW-{order.pk}: {order.product_name}'[:255],
        'amount': int(order.total_price),
        'callback_url': f'{callback_base}/api/payments/qpay/callback/{invoice.callback_token}/',
    })
    if not payload.get('invoice_id') or not payload.get('qr_image'):
        raise PaymentUnavailable()
    invoice.invoice_id = payload['invoice_id']
    invoice.qr_image = payload['qr_image']
    invoice.qr_text = payload.get('qr_text', '')
    invoice.urls = payload.get('urls', [])
    invoice.client_fingerprint = client.fingerprint
    invoice.save()
    return invoice


@transaction.atomic
def check_invoice(invoice):
    order = Order.objects.select_for_update().get(pk=invoice.order_id)
    if order.payment_status == 'paid':
        return True
    if not invoice.invoice_id:
        return False
    client = QPayClient(order.organization_id)
    if invoice.client_fingerprint != client.fingerprint:
        raise PaymentUnavailable('Байгууллагын QPay тохиргоо өөрчлөгдсөн байна.')
    rows = []
    for page in range(1, 21):
        payload = client.request('POST', '/v2/payment/check', {
            'object_type': 'INVOICE', 'object_id': invoice.invoice_id,
            'offset': {'page_number': page, 'page_limit': 100},
        })
        batch = payload.get('rows', [])
        rows.extend(batch)
        if len(rows) >= int(payload.get('count', 0)) or not batch:
            break
    else:
        raise PaymentUnavailable()
    try:
        paid_rows = [row for row in rows if row.get('payment_status') == 'PAID' and row.get('payment_currency') == 'MNT' and row.get('payment_id')]
        # Do not count the same transaction twice, even if an upstream page repeats.
        paid_rows = list({row['payment_id']: row for row in paid_rows}.values())
        paid = sum((Decimal(str(row['payment_amount'])) for row in paid_rows), Decimal(0))
        valid = paid.is_finite() and paid >= order.total_price
    except (InvalidOperation, KeyError, TypeError):
        raise PaymentUnavailable() from None
    invoice.checked_at = timezone.now()
    invoice.payment_ids = [row['payment_id'] for row in paid_rows]
    invoice.save(update_fields=['checked_at', 'payment_ids'])
    if valid:
        order.payment_status = 'paid'
        order.save(update_fields=['payment_status', 'updated_at'])
    return valid


def cancel_unpaid_invoice(order):
    if order.payment_status == 'paid':
        raise ValidationError('Төлөгдсөн захиалгын цуцлалт, буцаалтыг байгууллагатай тохиролцоно уу.')
    invoice = QPayInvoice.objects.filter(order=order).first()
    if invoice and invoice.invoice_id:
        if check_invoice(invoice):
            raise ValidationError('Төлбөр төлөгдсөн байна. Буцаалтыг байгууллагатай тохиролцоно уу.')
        QPayClient(order.organization_id).request('DELETE', '/v2/invoice/' + invoice.invoice_id)
