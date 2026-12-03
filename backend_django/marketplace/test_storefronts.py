from datetime import timedelta
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from community.models import Listing, Profile
from organizations.models import Category, Organization, Product
from .models import Order, Promotion, PromotionPlan
from .payments import QPayClient
from .promotions import check_promotion_payment


class StorefrontPromotionTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        User = get_user_model()
        cls.owner = User.objects.create_user('store-owner', first_name='Owner')
        cls.customer = User.objects.create_user('customer-2', first_name='Customer')
        cls.stranger = User.objects.create_user('stranger-2')
        cls.category, _ = Category.objects.get_or_create(name='Shop category')
        cls.store = Organization.objects.create(name='Private shop', category=cls.category, address='MAIN SHOP ADDRESS', latitude=47.9, longitude=106.9)
        Profile.objects.create(user=cls.owner, organization=cls.store)
        cls.goods = Product.objects.create(organization=cls.store, name='Advertised product', price=10000)
        cls.other_goods = Product.objects.create(organization=cls.store, name='Other product', price=15000)
        cls.plan = PromotionPlan.objects.create(name='VIP week', price=20000, duration_days=7)

    def setUp(self):
        cache.clear()
        self.client = APIClient()
        self.client.force_authenticate(self.owner)
        setting = self.settings(QPAY_PLATFORM_MERCHANT={'client_id':'platform', 'client_secret':'secret', 'invoice_code':'VIP'},
                                QPAY_MERCHANTS={str(self.store.pk): {'client_id':'business', 'client_secret':'separate-secret', 'invoice_code':'SALES'}},
                                QPAY_API_BASE_URL='https://merchant-sandbox.qpay.mn', QPAY_CALLBACK_BASE_URL='https://example.test')
        setting.enable()
        self.addCleanup(setting.disable)

    def promotion(self, product=None):
        response = self.client.post('/api/business/promotions/', {'product':(product or self.goods).pk, 'plan':self.plan.pk,
                                                                 'amount':1, 'paid_at':timezone.now().isoformat(), 'duration_days':365}, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        return Promotion.objects.get(pk=response.data['id'])

    def invoice(self, promotion):
        with patch('marketplace.promotions.QPayClient.request', return_value={'invoice_id':'vip-invoice', 'qr_image':'aW1hZ2U=', 'urls':[]}) as upstream:
            response = self.client.post(f'/api/business/promotions/{promotion.pk}/invoice/')
        self.assertEqual(response.status_code, 200, response.data)
        promotion.refresh_from_db()
        return upstream

    def paid_rows(self, amount='20000', currency='MNT', state='PAID'):
        return {'count':1, 'rows':[{'payment_id':'vip-payment', 'payment_status':state, 'payment_currency':currency, 'payment_amount':amount}]}

    def test_listing_binds_only_own_shop_and_public_seller_exposes_other_goods(self):
        ad = self.client.post('/api/listings/', {'title':'Store ad', 'category':self.category.name, 'price':1000, 'address':'AD LOCATION',
                                               'description':'Description', 'latitude':47.9,'longitude':106.9, 'organization':999}, format='json')
        self.assertEqual(ad.status_code, 201, ad.data)
        self.assertEqual(ad.data['organization'], self.store.pk)
        self.assertEqual(ad.data['organization_address'], self.store.address)
        self.assertEqual(ad.data['seller_id'], self.owner.pk)
        Listing.objects.create(owner=self.owner, category=self.category, title='Hidden ad', price=1000, address='Secret', description='Secret', latitude=47.9, longitude=106.9, is_active=False)
        self.client.force_authenticate(None)
        seller = self.client.get(f'/api/sellers/{self.owner.pk}/').data
        self.assertEqual([item['id'] for item in seller['listings']], [ad.data['id']])
        self.assertNotIn('email', seller)
        store = self.client.get(f'/api/organizations/{self.store.pk}/').data
        self.assertEqual({p['id'] for p in store['products']}, {self.goods.pk, self.other_goods.pk})
        self.assertEqual(store['listings'][0]['id'], ad.data['id'])

    def test_personal_seller_has_own_store_without_needing_a_business(self):
        self.client.force_authenticate(self.customer)
        ad = self.client.post('/api/listings/', {'title':'Personal ad','category':self.category.name,'price':1000,'address':'PUBLIC AD ADDRESS','description':'Description','latitude':47.9,'longitude':106.9},format='json')
        self.assertEqual(ad.status_code,201)
        self.assertIsNone(ad.data['organization'])
        self.client.force_authenticate(None)
        result = self.client.get(f'/api/sellers/{self.customer.pk}/')
        self.assertEqual(result.status_code,200)
        self.assertEqual(result.data['listings'][0]['seller_id'],self.customer.pk)
        self.assertNotIn('phone',result.data)

    def test_food_filter_returns_restaurants_and_menu_only(self):
        category = Category.objects.create(name='Food category',icon='restaurant')
        restaurant = Organization.objects.create(name='Cafe',category=category,kind='food',address='FOOD ADDRESS')
        meal = Product.objects.create(organization=restaurant,name='Lunch',price=20000)
        result = self.client.get('/api/search/?kind=food').data
        self.assertEqual([item['id'] for item in result['organizations']],[restaurant.pk])
        self.assertEqual([item['id'] for item in result['products']],[meal.pk])
        self.assertEqual(result['services'],[])
        self.assertEqual(self.client.get('/api/search/').data['restaurants'][0]['id'],restaurant.pk)

    def test_only_owner_can_purchase_and_no_client_can_forge_price_or_paid_state(self):
        self.client.force_authenticate(self.stranger)
        self.assertEqual(self.client.post('/api/business/promotions/',{'product':self.goods.pk,'plan':self.plan.pk},format='json').status_code,400)
        self.client.force_authenticate(self.owner)
        promotion=self.promotion()
        self.assertEqual(promotion.amount,20000)
        self.assertEqual(promotion.duration_days,7)
        self.assertIsNone(promotion.paid_at)
        self.assertFalse(self.client.get('/api/search/').data['home_vip'])
        self.client.force_authenticate(self.stranger)
        self.assertEqual(self.client.post(f'/api/business/promotions/{promotion.pk}/invoice/').status_code,404)
        self.assertEqual(self.client.post(f'/api/business/promotions/{promotion.pk}/payment/').status_code,404)

    def test_vip_invoice_uses_platform_account_and_persistent_invoice_key(self):
        promotion=self.promotion()
        upstream=self.invoice(promotion)
        body=upstream.call_args.args[2]
        self.assertEqual(body['invoice_code'],'VIP')
        self.assertEqual(body['amount'],20000)
        self.assertTrue(body['sender_invoice_no'].startswith('VIP-'))
        self.assertIn('/api/payments/qpay/promotions/',body['callback_url'])
        with patch('marketplace.promotions.QPayClient.request') as second:
            self.assertEqual(self.client.post(f'/api/business/promotions/{promotion.pk}/invoice/').status_code,200)
            second.assert_not_called()
        self.assertEqual(QPayClient(self.store.pk).config['invoice_code'],'SALES')

    def test_missing_platform_credentials_never_fall_back_to_shop_account(self):
        promotion=self.promotion()
        with self.settings(QPAY_PLATFORM_MERCHANT={}), patch('marketplace.promotions.QPayClient.request') as upstream:
            self.assertEqual(self.client.post(f'/api/business/promotions/{promotion.pk}/invoice/').status_code,503)
            upstream.assert_not_called()
        promotion.refresh_from_db()
        self.assertFalse(promotion.invoice_id)

    def test_payment_check_rejects_partial_wrong_currency_pending_and_duplicate_rows(self):
        promotion=self.promotion()
        self.invoice(promotion)
        bad=[self.paid_rows('19999'),self.paid_rows(currency='USD'),self.paid_rows(state='PENDING'),
             {'count':2,'rows':self.paid_rows('10000')['rows']*2}]
        for payload in bad:
            with patch('marketplace.promotions.QPayClient.request',return_value=payload):
                self.assertFalse(self.client.post(f'/api/business/promotions/{promotion.pk}/payment/').data['paid'])
        promotion.refresh_from_db()
        self.assertIsNone(promotion.starts_at)
        self.assertEqual(self.client.get('/api/search/').data['home_vip'],[])

    def test_verified_callback_activates_once_then_expiry_and_moderation_remove_priority(self):
        promotion=self.promotion()
        self.invoice(promotion)
        self.client.force_authenticate(None)
        with patch('marketplace.promotions.QPayClient.request',return_value=self.paid_rows()):
            result=self.client.post(f'/api/payments/qpay/promotions/{promotion.callback_token}/',{'paid':True},format='json')
        self.assertTrue(result.data['paid'])
        promotion.refresh_from_db()
        first_start=promotion.starts_at
        self.assertEqual(promotion.ends_at-first_start,timedelta(days=7))
        with patch('marketplace.promotions.QPayClient.request') as upstream:
            self.assertTrue(self.client.get(f'/api/payments/qpay/promotions/{promotion.callback_token}/').data['paid'])
            upstream.assert_not_called()
        promotion.refresh_from_db()
        self.assertEqual(promotion.starts_at,first_start)
        self.assertEqual(self.client.get('/api/search/').data['home_vip'][0]['id'],self.goods.pk)
        promotion.ends_at=timezone.now()-timedelta(seconds=1)
        promotion.save(update_fields=['ends_at'])
        self.assertEqual(self.client.get('/api/search/').data['home_vip'],[])
        promotion.ends_at=timezone.now()+timedelta(days=1)
        promotion.revoked=True
        promotion.save(update_fields=['ends_at','revoked'])
        self.assertEqual(self.client.get('/api/search/').data['home_vip'],[])

    def test_snapshot_survives_plan_changes_and_pending_purchases_do_not_duplicate(self):
        promotion=self.promotion()
        repeat=self.client.post('/api/business/promotions/',{'product':self.goods.pk,'plan':self.plan.pk},format='json')
        self.assertEqual(repeat.data['id'],promotion.pk)
        self.assertEqual(Promotion.objects.count(),1)
        self.plan.price=50000
        self.plan.save(update_fields=['price'])
        self.assertEqual(self.client.post('/api/business/promotions/',{'product':self.goods.pk,'plan':self.plan.pk},format='json').status_code,400)
        self.assertEqual(self.invoice(promotion).call_args.args[2]['amount'],20000)

    def test_cancel_detects_a_late_payment_and_keeps_its_verified_activation(self):
        promotion=self.promotion()
        self.invoice(promotion)
        with patch('marketplace.promotions.QPayClient.request',return_value=self.paid_rows()):
            response=self.client.post(f'/api/business/promotions/{promotion.pk}/cancel/')
        self.assertEqual(response.status_code,400)
        promotion.refresh_from_db()
        self.assertIsNotNone(promotion.paid_at)
        self.assertFalse(promotion.revoked)

    def test_paid_renewals_start_after_the_current_paid_period(self):
        first=self.promotion()
        self.invoice(first)
        with patch('marketplace.promotions.QPayClient.request',return_value=self.paid_rows()):
            self.assertTrue(check_promotion_payment(first))
        first.refresh_from_db()
        second=self.promotion()
        self.invoice(second)
        with patch('marketplace.promotions.QPayClient.request',return_value=self.paid_rows()):
            self.assertTrue(check_promotion_payment(second))
        second.refresh_from_db()
        self.assertEqual(second.starts_at,first.ends_at)
        self.assertEqual(second.ends_at-second.starts_at,timedelta(days=7))
        before=second.ends_at
        self.assertTrue(check_promotion_payment(second))
        second.refresh_from_db()
        self.assertEqual(second.ends_at,before)

    def test_revoked_placement_still_records_a_late_verified_payment_without_showing_an_ad(self):
        promotion=self.promotion()
        self.invoice(promotion)
        promotion.revoked=True
        promotion.save(update_fields=['revoked'])
        with patch('marketplace.promotions.QPayClient.request',return_value=self.paid_rows()):
            self.assertTrue(check_promotion_payment(promotion))
        promotion.refresh_from_db()
        self.assertIsNotNone(promotion.paid_at)
        self.assertTrue(promotion.revoked)
        self.assertEqual(self.client.get('/api/search/').data['home_vip'],[])

    def test_failed_invoice_retry_keeps_the_same_sender_number_and_request(self):
        from .payments import PaymentUnavailable
        promotion=self.promotion()
        with patch('marketplace.promotions.QPayClient.request',side_effect=PaymentUnavailable()) as failed:
            self.assertEqual(self.client.post(f'/api/business/promotions/{promotion.pk}/invoice/').status_code,503)
        self.assertEqual(Promotion.objects.count(),1)
        retry=self.invoice(promotion)
        self.assertEqual(failed.call_args.args[2]['sender_invoice_no'],retry.call_args.args[2]['sender_invoice_no'])

    def test_trend_counts_only_recent_paid_completed_orders_and_vip_ranks_before_it(self):
        now=timezone.now()
        def order(product,**extra):
            return Order.objects.create(customer=self.customer,organization=self.store,product=product,product_name=product.name,
                kind='product',quantity=1,unit_price=100,total_price=100,contact_phone='99112233',**extra)
        order(self.other_goods,status='completed',payment_status='paid',completed_at=now)
        order(self.goods,status='completed',payment_status='unpaid',completed_at=now)
        order(self.goods,status='completed',payment_status='paid',completed_at=now-timedelta(days=8))
        order(self.goods,status='pending',payment_status='paid')
        result=self.client.get('/api/search/').data
        self.assertEqual([p['id'] for p in result['home_trending']],[self.other_goods.pk])
        self.assertEqual(result['home_trending'][0]['recent_orders'],1)
        promotion=self.promotion()
        self.invoice(promotion)
        with patch('marketplace.promotions.QPayClient.request',return_value=self.paid_rows()):
            self.assertTrue(check_promotion_payment(promotion))
        result=self.client.get('/api/search/').data
        self.assertEqual(result['products'][0]['id'],self.goods.pk)
        self.assertTrue(result['products'][0]['is_vip'])
        self.store.is_active=False
        self.store.save(update_fields=['is_active'])
        result=self.client.get('/api/search/').data
        self.assertFalse(result['home_vip'])
        self.assertFalse(result['home_trending'])
