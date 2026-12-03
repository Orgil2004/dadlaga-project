import time
from datetime import timedelta
from decimal import Decimal
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from community.models import Listing, Profile
from organizations.models import Category, Organization, Product
from .models import Order, Review, QPayInvoice
from .payments import QPayClient, create_invoice, PaymentUnavailable


class MarketplaceTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        User = get_user_model()
        cls.owner = User.objects.create_user('provider', first_name='Provider')
        cls.buyer = User.objects.create_user('customer', first_name='Customer')
        cls.other = User.objects.create_user('outsider', first_name='Other')
        cls.category, _ = Category.objects.get_or_create(name='Компьютер, утас засвар')
        cls.store = Organization.objects.create(name='ТЕХНО ТӨВ', category=cls.category, address='Баянзүрх 3-р хороо',
                                                district='Баянзүрх', phone='99112233', latitude=47.9, longitude=106.9)
        Profile.objects.create(user=cls.owner, organization=cls.store)
        cls.goods = Product.objects.create(organization=cls.store, name='Цэнэглэгч', description='Компьютерийн цэнэглэгч', price=10000)
        cls.service = Product.objects.create(organization=cls.store, name='Компьютер засвар', description='Дэлгэц засварлана',
                                             price=50000, kind='service', duration_minutes=60)
        cls.ad = Listing.objects.create(owner=cls.buyer, category=cls.category, title='Компьютер зарна', description='Шинэ компьютер',
                                        address='Баянзүрх', price=100000, latitude=47.9, longitude=106.9)

    def setUp(self):
        cache.clear()
        self.client = APIClient()
        self.client.force_authenticate(user=self.buyer)
        self.config = self.settings(
            QPAY_MERCHANTS={str(self.store.pk): {'client_id': 'merchant-one', 'client_secret': 'server-only-secret', 'invoice_code': 'INVOICE-ONE'}},
            QPAY_API_BASE_URL='https://merchant-sandbox.qpay.mn', QPAY_CALLBACK_BASE_URL='https://test.example.com',
        )
        self.config.enable()
        self.addCleanup(self.config.disable)

    def order(self, product=None, **extra):
        response = self.client.post('/api/orders/', {'product': (product or self.goods).pk, 'contact_phone': '99112233', **extra}, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        return Order.objects.get(pk=response.data['id'])

    def invoice(self, order):
        with patch('marketplace.payments.QPayClient.request', return_value={'invoice_id': f'qpay-{order.pk}', 'qr_image': 'aW1hZ2U=', 'qr_text': 'QR', 'urls': []}):
            response = self.client.post(f'/api/orders/{order.pk}/invoice/')
        self.assertEqual(response.status_code, 200, response.data)
        return QPayInvoice.objects.get(order=order)

    def test_unicode_search_finds_business_offers_and_ads_together(self):
        response = self.client.get('/api/search/', {'q': 'КОМПЬЮТЕР'})
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data['counts'], {'organizations': 1, 'products': 1, 'services': 1, 'listings': 1})
        self.assertEqual(response.data['organizations'][0]['id'], self.store.pk)
        self.assertEqual(response.data['services'][0]['organization_name'], self.store.name)
        self.assertEqual(self.client.get('/api/search/', {'q': 'zasvar'}).data['counts']['services'], 1)
        self.assertEqual(self.client.get('/api/search/', {'q': 'компьютер', 'location': 'БАЯНЗҮРХ'}).data['total'], 4)

    def test_search_filters_type_category_location_and_pages(self):
        result = self.client.get('/api/search/', {'q': 'компьютер', 'kind': 'services', 'category': self.category.name}).data
        self.assertEqual(result['total'], 1)
        self.assertEqual(result['products'], [])
        self.assertEqual(self.client.get('/api/search/', {'location': 'Хан-Уул'}).data['total'], 0)
        for index in range(15):
            Product.objects.create(organization=self.store, name=f'Бараа {index}', price=100)
        page1 = self.client.get('/api/search/', {'kind': 'products'}).data
        page2 = self.client.get('/api/search/', {'kind': 'products', 'page': 2}).data
        self.assertEqual(len(page1['products']), 12)
        self.assertEqual(len(page2['products']), 4)
        self.assertTrue(page1['has_more'])
        self.assertFalse(page2['has_more'])
        self.assertEqual(self.client.get('/api/search/', {'page': 'bad'}).status_code, 400)

    def test_hidden_offers_and_businesses_do_not_leak_through_search(self):
        Product.objects.create(organization=self.store, name='Нууц түлхүүр', price=100, is_active=False)
        self.assertEqual(self.client.get('/api/search/', {'q': 'НУУЦ'}).data['total'], 0)
        self.store.is_active = False
        self.store.save()
        result = self.client.get('/api/search/', {'q': 'компьютер'}).data
        self.assertEqual(result['counts']['organizations'], 0)
        self.assertEqual(result['counts']['services'], 0)
        self.assertEqual(self.client.get('/api/organizations/').data, [])

    def test_business_registration_binds_owner_and_does_not_grant_staff_or_verification(self):
        self.client.force_authenticate(user=self.other)
        response = self.client.post('/api/business/', {
            'name': 'Шинэ засвар', 'category': self.category.name, 'address': 'Хан-Уул', 'phone': '88112233',
            'latitude': 47.8, 'longitude': 106.8, 'kind': 'service', 'verification_status': 'approved', 'is_demo': True,
        }, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data['organization']['verification_status'], 'pending')
        self.assertFalse(response.data['organization']['is_demo'])
        self.other.refresh_from_db()
        self.assertFalse(self.other.is_staff)
        self.assertEqual(self.other.profile.organization_id, response.data['organization']['id'])
        self.assertEqual(self.client.post('/api/business/', {}).status_code, 400)
        self.assertEqual(self.client.patch('/api/business/', {'description': 'Шинэ тайлбар'}).status_code, 200)

    def test_merchant_can_only_manage_own_offers_and_deletion_keeps_order_history(self):
        self.client.force_authenticate(user=self.other)
        self.assertEqual(self.client.patch(f'/api/business/offers/{self.goods.pk}/', {'price': 1}).status_code, 404)
        self.assertEqual(self.client.post('/api/business/offers/', {'name': 'Bad', 'price': 100}).status_code, 400)
        self.client.force_authenticate(user=self.owner)
        response = self.client.post('/api/business/offers/', {'name': 'Утас засвар', 'price': '15000', 'kind': 'service', 'duration_minutes': 30,
                                                             'organization': 999999}, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data['organization'], self.store.pk)
        self.assertEqual(self.client.delete(f'/api/business/offers/{self.goods.pk}/').status_code, 204)
        self.goods.refresh_from_db()
        self.assertFalse(self.goods.is_active)

    def test_price_and_order_state_are_server_owned_and_customer_data_is_private(self):
        order = self.order(quantity=2, unit_price=1, total_price=1, status='completed', payment_status='paid', customer=self.other.pk)
        self.assertEqual(order.total_price, Decimal(20000))
        self.assertEqual(order.status, 'pending')
        self.assertEqual(order.payment_status, 'unpaid')
        self.assertEqual(order.customer, self.buyer)
        self.goods.price = 99999
        self.goods.save()
        self.assertEqual(self.client.get('/api/orders/').data[0]['unit_price'], '10000')
        self.client.force_authenticate(user=self.other)
        self.assertEqual(self.client.get('/api/orders/').data, [])
        self.assertEqual(self.client.patch(f'/api/orders/{order.pk}/status/', {'status': 'cancelled'}).status_code, 404)
        self.assertEqual(self.client.post(f'/api/orders/{order.pk}/invoice/').status_code, 404)

    def test_booking_requires_future_time_and_rejects_overlapping_slots(self):
        self.assertEqual(self.client.post('/api/orders/', {'product': self.service.pk, 'contact_phone': '99112233'}).status_code, 400)
        future = timezone.now() + timedelta(days=1)
        self.order(self.service, scheduled_for=future.isoformat())
        overlap = self.client.post('/api/orders/', {'product': self.service.pk, 'contact_phone': '99112233', 'scheduled_for': (future + timedelta(minutes=30)).isoformat()})
        self.assertEqual(overlap.status_code, 400)
        self.order(self.service, scheduled_for=(future + timedelta(minutes=60)).isoformat())
        self.assertEqual(self.client.post('/api/orders/', {'product': self.service.pk, 'contact_phone': '99112233', 'scheduled_for': (future - timedelta(days=2)).isoformat()}).status_code, 400)

    def test_delivery_requires_address_quantity_is_bounded_and_stock_is_checked(self):
        for extra in [{'quantity': 0}, {'quantity': 100}, {'fulfillment': 'delivery'}]:
            self.assertEqual(self.client.post('/api/orders/', {'product': self.goods.pk, 'contact_phone': '99112233', **extra}).status_code, 400)
        self.goods.in_stock = False
        self.goods.save()
        self.assertEqual(self.client.post('/api/orders/', {'product': self.goods.pk, 'contact_phone': '99112233'}).status_code, 400)

    def test_demo_businesses_do_not_accept_real_orders(self):
        self.store.is_demo = True
        self.store.save()
        self.assertEqual(self.client.post('/api/orders/', {'product': self.goods.pk, 'contact_phone': '99112233'}).status_code, 400)

    def test_only_merchant_can_confirm_paid_order_and_complete_it_before_review(self):
        order = self.order()
        path = f'/api/orders/{order.pk}/status/'
        self.assertEqual(self.client.patch(path, {'status': 'confirmed'}).status_code, 400)
        self.client.force_authenticate(user=self.owner)
        self.assertEqual(self.client.patch(path, {'status': 'confirmed'}).status_code, 400)
        order.payment_status = 'paid'
        order.save()
        self.assertEqual(self.client.patch(path, {'status': 'completed'}).status_code, 400)
        self.assertEqual(self.client.patch(path, {'status': 'confirmed'}).status_code, 200)
        self.assertEqual(self.client.patch(path, {'status': 'completed'}).status_code, 200)
        self.client.force_authenticate(user=self.buyer)
        response = self.client.post('/api/reviews/', {'order': order.pk, 'rating': 5, 'text': 'Сайн үйлчилгээ.'})
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(self.client.post('/api/reviews/', {'order': order.pk, 'rating': 4, 'text': 'Again'}).status_code, 400)
        public = APIClient().get(f'/api/organizations/{self.store.pk}/').data
        self.assertEqual(public['average_rating'], 5)
        self.assertEqual(public['review_count'], 1)
        review = APIClient().get(f'/api/organizations/{self.store.pk}/reviews/').data[0]
        self.assertEqual(review['customer_name'], 'Customer')
        self.assertNotIn('contact_phone', review)

    def test_pending_order_or_outsider_cannot_leave_review(self):
        order = self.order()
        self.assertEqual(self.client.post('/api/reviews/', {'order': order.pk, 'rating': 5, 'text': 'Bad'}).status_code, 400)
        order.status = 'completed'
        order.save()
        self.client.force_authenticate(user=self.other)
        self.assertEqual(self.client.post('/api/reviews/', {'order': order.pk, 'rating': 5, 'text': 'Bad'}).status_code, 404)
        self.client.force_authenticate(user=self.buyer)
        self.assertEqual(self.client.post('/api/reviews/', {'order': order.pk, 'rating': 6, 'text': 'Bad'}).status_code, 400)

    def test_qpay_credentials_are_per_business_and_missing_config_does_not_fake_payment(self):
        order = self.order()
        with self.settings(QPAY_MERCHANTS={}):
            self.assertEqual(self.client.post(f'/api/orders/{order.pk}/invoice/').status_code, 503)
        order.refresh_from_db()
        self.assertEqual(order.payment_status, 'unpaid')
        self.client.force_authenticate(user=self.owner)
        response = self.client.get('/api/business/')
        self.assertTrue(response.data['qpay_ready'])
        self.assertNotIn('server-only-secret', str(response.data))

    def test_invoice_is_reused_and_amount_comes_from_order_snapshot(self):
        order = self.order(quantity=3)
        invoice = self.invoice(order)
        with patch('marketplace.payments.QPayClient.request') as request:
            response = self.client.post(f'/api/orders/{order.pk}/invoice/', {'amount': 1})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['invoice_id'], invoice.invoice_id)
        self.assertEqual(response.data['amount'], '30000')
        request.assert_not_called()

    def test_invoice_timeout_retains_the_same_sender_number_on_retry(self):
        order = self.order()
        with patch('marketplace.payments.QPayClient.request', side_effect=PaymentUnavailable()) as first:
            with self.assertRaises(PaymentUnavailable):
                create_invoice(order)
        marker = QPayInvoice.objects.get(order=order)
        with patch('marketplace.payments.QPayClient.request', return_value={'invoice_id': 'retry', 'qr_image': 'aW1hZ2U='}) as second:
            create_invoice(order)
        self.assertEqual(first.call_args.args[2]['sender_invoice_no'], second.call_args.args[2]['sender_invoice_no'])
        self.assertEqual(marker.callback_token, QPayInvoice.objects.get(order=order).callback_token)

    def test_negotiable_job_ad_accepts_no_price_and_remains_searchable(self):
        data = {'title': 'Засварчин ажилд авна', 'category': 'Ажлын байр', 'kind': 'job', 'negotiable': True,
                'price': None, 'address': 'Баянзүрх', 'description': 'Цалин тохиролцоно', 'latitude': 47.9, 'longitude': 106.9}
        result = self.client.post('/api/listings/', data, format='json')
        self.assertEqual(result.status_code, 201, result.data)
        self.assertIsNone(result.data['price'])
        self.assertEqual(self.client.get('/api/search/', {'q': 'ЗАСВАРЧИН', 'kind': 'listings'}).data['total'], 1)

    def test_untrusted_callback_cannot_mark_payment_without_qpay_confirmation(self):
        order = self.order()
        invoice = self.invoice(order)
        callback = f'/api/payments/qpay/callback/{invoice.callback_token}/'
        with patch('marketplace.payments.QPayClient.request', return_value={'count': 0, 'paid_amount': 999999, 'rows': []}):
            result = APIClient().post(callback, {'paid': True, 'amount': 999999})
        self.assertFalse(result.data['paid'])
        order.refresh_from_db()
        self.assertEqual(order.payment_status, 'unpaid')
        payload = {'count': 1, 'rows': [{'payment_id': 'payment-one', 'payment_status': 'PAID', 'payment_currency': 'MNT', 'payment_amount': '10000'}]}
        with patch('marketplace.payments.QPayClient.request', return_value=payload):
            self.assertTrue(APIClient().post(callback).data['paid'])
        order.refresh_from_db()
        self.assertEqual(order.payment_status, 'paid')

    def test_partial_wrong_currency_or_duplicate_transactions_do_not_complete_payment(self):
        order = self.order()
        self.invoice(order)
        path = f'/api/orders/{order.pk}/payment/'
        for rows in [
            [{'payment_id': 'one', 'payment_status': 'PAID', 'payment_currency': 'USD', 'payment_amount': '10000'}],
            [{'payment_id': 'one', 'payment_status': 'PAID', 'payment_currency': 'MNT', 'payment_amount': '5000'}] * 2,
            [{'payment_id': 'one', 'payment_status': 'PENDING', 'payment_currency': 'MNT', 'payment_amount': '10000'}],
        ]:
            with patch('marketplace.payments.QPayClient.request', return_value={'count': len(rows), 'rows': rows}):
                self.assertFalse(self.client.post(path).data['paid'])

    def test_unpaid_order_can_cancel_but_paid_order_requires_refund_agreement(self):
        order = self.order()
        self.assertEqual(self.client.patch(f'/api/orders/{order.pk}/status/', {'status': 'cancelled'}).status_code, 200)
        paid = self.order()
        paid.payment_status = 'paid'
        paid.save()
        self.assertEqual(self.client.patch(f'/api/orders/{paid.pk}/status/', {'status': 'cancelled'}).status_code, 400)

    def test_qpay_token_is_cached_with_actual_expiry_and_never_returned_to_client(self):
        client = QPayClient(self.store.pk)
        with patch.object(client, '_http', return_value={'access_token': 'server-token', 'expires_in': int(time.time()) + 1000}) as http:
            self.assertEqual(client.token(), 'server-token')
            self.assertEqual(client.token(), 'server-token')
            self.assertEqual(http.call_count, 1)
            self.assertTrue(http.call_args.kwargs['authorization'].startswith('Basic '))
