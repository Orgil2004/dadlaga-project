from datetime import timedelta
from decimal import Decimal, InvalidOperation

from django.conf import settings
from django.db import transaction
from django.db.models import Max
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from organizations.models import Product
from .models import Promotion
from .payments import QPayClient, PaymentUnavailable


def verify_invoice_payment(client, invoice_id, amount):
    rows = []
    for page in range(1, 21):
        payload = client.request('POST', '/v2/payment/check', {
            'object_type': 'INVOICE', 'object_id': invoice_id,
            'offset': {'page_number': page, 'page_limit': 100},
        })
        if not isinstance(payload, dict):
            raise PaymentUnavailable()
        batch = payload.get('rows', [])
        if not isinstance(batch, list):
            raise PaymentUnavailable()
        rows.extend(batch)
        try:
            count = int(payload.get('count', 0))
        except (TypeError, ValueError):
            raise PaymentUnavailable() from None
        if len(rows) >= count or not batch:
            break
    else:
        raise PaymentUnavailable()
    try:
        paid_rows = {row['payment_id']: row for row in rows if row.get('payment_status') == 'PAID'
                     and row.get('payment_currency') == 'MNT' and row.get('payment_id')}
        paid = sum((Decimal(str(row['payment_amount'])) for row in paid_rows.values()), Decimal(0))
        valid = paid.is_finite() and paid >= amount
    except (InvalidOperation, KeyError, TypeError, AttributeError):
        raise PaymentUnavailable() from None
    return valid, list(paid_rows)


@transaction.atomic
def create_promotion_invoice(promotion):
    promotion = Promotion.objects.select_for_update().get(pk=promotion.pk)
    if promotion.revoked:
        raise ValidationError('Цуцалсан VIP байршуулалтын төлбөр төлөх боломжгүй.')
    client = QPayClient(platform=True)
    base = settings.QPAY_CALLBACK_BASE_URL.rstrip('/')
    if not base.startswith('https://'):
        raise PaymentUnavailable('VIP төлбөрийн callback HTTPS хаягийг тохируулна уу.')
    if promotion.client_fingerprint and promotion.client_fingerprint != client.fingerprint:
        raise PaymentUnavailable('Платформын төлбөрийн данс өөрчлөгдсөн байна. Админд хандана уу.')
    if promotion.invoice_id:
        return promotion
    payload = client.request('POST', '/v2/invoice', {
        'invoice_code': client.config['invoice_code'],
        'sender_invoice_no': f'VIP-{promotion.pk}-{promotion.callback_token.hex[:8]}',
        'invoice_receiver_code': str(promotion.purchaser_id),
        'invoice_description': f'HaanaVe VIP-{promotion.pk}: {promotion.plan_name}'[:255],
        'amount': int(promotion.amount),
        'callback_url': f'{base}/api/payments/qpay/promotions/{promotion.callback_token}/',
    })
    if not payload.get('invoice_id') or not payload.get('qr_image'):
        raise PaymentUnavailable()
    promotion.invoice_id = payload['invoice_id']
    promotion.qr_text = payload.get('qr_text', '')
    promotion.qr_image = payload['qr_image']
    promotion.urls = payload.get('urls', [])
    promotion.client_fingerprint = client.fingerprint
    promotion.save(update_fields=['invoice_id', 'qr_text', 'qr_image', 'urls', 'client_fingerprint'])
    return promotion


@transaction.atomic
def check_promotion_payment(promotion):
    # Lock the product as well: concurrent renewals must not overlap.
    Product.objects.select_for_update().get(pk=promotion.product_id)
    promotion = Promotion.objects.select_for_update().get(pk=promotion.pk)
    if promotion.paid_at:
        return True
    if not promotion.invoice_id:
        return False
    client = QPayClient(platform=True)
    if promotion.client_fingerprint != client.fingerprint:
        raise PaymentUnavailable('Платформын QPay данс өөрчлөгдсөн байна.')
    paid, ids = verify_invoice_payment(client, promotion.invoice_id, promotion.amount)
    promotion.checked_at = timezone.now()
    promotion.payment_ids = ids
    if paid:
        now = timezone.now()
        last_end = Promotion.objects.filter(product=promotion.product, paid_at__isnull=False, revoked=False,
                                             ends_at__gt=now).aggregate(value=Max('ends_at'))['value']
        promotion.paid_at = now
        promotion.starts_at = max(now, last_end) if last_end else now
        promotion.ends_at = promotion.starts_at + timedelta(days=promotion.duration_days)
    promotion.save(update_fields=['checked_at', 'payment_ids', 'paid_at', 'starts_at', 'ends_at'])
    return paid


@transaction.atomic
def cancel_promotion(promotion):
    Product.objects.select_for_update().get(pk=promotion.product_id)
    promotion = Promotion.objects.select_for_update().get(pk=promotion.pk)
    if promotion.paid_at:
        return False
    if promotion.revoked:
        return True
    if promotion.invoice_id:
        if check_promotion_payment(promotion):
            return False
        QPayClient(platform=True).request('DELETE', '/v2/invoice/' + promotion.invoice_id)
    promotion.revoked = True
    promotion.save(update_fields=['revoked'])
    return True
