from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.test import TestCase
from rest_framework.test import APIClient

from organizations.models import Category, Organization
from .models import Profile, Listing, SavedListing, Message, Conversation


class CommunityAPITests(TestCase):
    @classmethod
    def setUpTestData(cls):
        User = get_user_model()
        cls.seller = User.objects.create_user('seller@example.com', email='seller@example.com', first_name='Seller', password='Seller-strong-451!')
        cls.buyer = User.objects.create_user('buyer@example.com', email='buyer@example.com', first_name='Buyer', password='Buyer-strong-451!')
        cls.stranger = User.objects.create_user('stranger@example.com', email='stranger@example.com', first_name='Stranger', password='Other-strong-451!')
        cls.category, _ = Category.objects.get_or_create(name='Хувцас')
        cls.ad = Listing.objects.create(owner=cls.seller, category=cls.category, title='Хүрэм', price=50000,
                                        address='Улаанбаатар', description='Шинэ хүрэм', latitude=47.9, longitude=106.9)

    def setUp(self):
        cache.clear()
        self.client = APIClient()

    def signin(self, user):
        self.client.force_authenticate(user=user)

    def test_register_login_profile_persist_and_logout_revokes_token(self):
        response = self.client.post('/api/auth/register/', {
            'name': 'Бат', 'email': 'BAT@example.com', 'password': 'Strong-register-643!',
        }, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        user = get_user_model().objects.get(username='bat@example.com')
        self.assertTrue(user.check_password('Strong-register-643!'))
        self.assertNotEqual(user.password, 'Strong-register-643!')
        login = self.client.post('/api/auth/login/', {'email': 'BAT@example.com', 'password': 'Strong-register-643!'}, format='json')
        self.assertEqual(login.status_code, 200)
        token = login.data['token']
        self.client.credentials(HTTP_AUTHORIZATION=f'Token {token}')
        response = self.client.patch('/api/auth/me/', {'name': 'Бат-Эрдэнэ', 'phone': '99112233', 'bio': 'Сайн байна уу', 'is_staff': True}, format='json')
        self.assertEqual(response.status_code, 200, response.data)
        user.refresh_from_db()
        self.assertFalse(user.is_staff)
        fresh = APIClient()
        fresh.credentials(HTTP_AUTHORIZATION=f'Token {token}')
        profile = fresh.get('/api/auth/me/').data
        self.assertEqual((profile['name'], profile['phone'], profile['bio']), ('Бат-Эрдэнэ', '99112233', 'Сайн байна уу'))
        self.assertEqual(self.client.post('/api/auth/logout/').status_code, 204)
        self.assertEqual(fresh.get('/api/auth/me/').status_code, 401)

    def test_duplicate_email_weak_password_wrong_password_and_inactive_user(self):
        response = self.client.post('/api/auth/register/', {'name': 'Other', 'email': 'SELLER@example.com', 'password': 'Strong-register-643!'})
        self.assertEqual(response.status_code, 400)
        response = self.client.post('/api/auth/register/', {'name': 'Other', 'email': 'new@example.com', 'password': '123456'})
        self.assertEqual(response.status_code, 400)
        self.assertEqual(self.client.post('/api/auth/login/', {'email': self.seller.email, 'password': 'wrong'}).status_code, 400)
        self.seller.is_active = False
        self.seller.save()
        self.assertEqual(self.client.post('/api/auth/login/', {'email': self.seller.email, 'password': 'Seller-strong-451!'}).status_code, 400)

    def test_private_endpoints_require_authentication(self):
        for path in ['workspace/', 'auth/me/', 'saved/', 'conversations/']:
            self.assertEqual(self.client.get(f'/api/{path}').status_code, 401)
        self.assertEqual(self.client.post('/api/listings/', {}).status_code, 401)
        self.assertEqual(self.client.get('/api/listings/').status_code, 200)

    def test_listing_persists_is_public_and_only_owner_can_change_it(self):
        self.signin(self.buyer)
        payload = {'title': 'Гутал', 'category': self.category.name, 'price': 120000, 'address': 'Төв',
                   'description': 'Шинэ', 'latitude': 47.91, 'longitude': 106.92, 'owner': self.seller.pk}
        response = self.client.post('/api/listings/', payload, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        listing = Listing.objects.get(pk=response.data['id'])
        self.assertEqual(listing.owner, self.buyer)
        self.assertTrue(response.data['isMine'])
        public = APIClient().get(f'/api/listings/{listing.pk}/')
        self.assertEqual(public.data['title'], 'Гутал')
        self.assertFalse(public.data['isMine'])
        self.signin(self.stranger)
        self.assertEqual(self.client.patch(f'/api/listings/{listing.pk}/', {'title': 'Hacked'}).status_code, 403)
        self.assertEqual(self.client.delete(f'/api/listings/{listing.pk}/').status_code, 403)
        self.signin(self.buyer)
        self.assertEqual(self.client.patch(f'/api/listings/{listing.pk}/', {'title': 'Updated'}).status_code, 200)

    def test_listing_validation_rejects_invalid_category_price_and_coordinates(self):
        self.signin(self.buyer)
        base = {'title': 'Гутал', 'category': self.category.name, 'price': 120000, 'address': 'Төв',
                'description': 'Шинэ', 'latitude': 47.91, 'longitude': 106.92}
        for invalid in [{'price': 0}, {'price': -1}, {'price': 1000000000000}, {'latitude': 'NaN'},
                        {'longitude': 'inf'}, {'latitude': 91}, {'longitude': 181}, {'category': 'Missing'}]:
            response = self.client.post('/api/listings/', {**base, **invalid}, format='json')
            self.assertEqual(response.status_code, 400, response.data)
        self.category.is_active = False
        self.category.save()
        self.assertEqual(self.client.post('/api/listings/', base, format='json').status_code, 400)

    def test_saved_listings_are_idempotent_persisted_and_private(self):
        self.signin(self.buyer)
        for _ in range(2):
            self.assertEqual(self.client.post('/api/saved/', {'listing': self.ad.pk}).status_code, 201)
        self.assertEqual(SavedListing.objects.filter(user=self.buyer).count(), 1)
        self.assertEqual(self.client.get('/api/workspace/').data['saved'], [self.ad.pk])
        self.signin(self.stranger)
        self.assertEqual(self.client.get('/api/saved/').data, [])
        self.client.delete(f'/api/saved/{self.ad.pk}/')
        self.assertEqual(SavedListing.objects.filter(user=self.buyer).count(), 1)
        self.signin(self.buyer)
        self.assertEqual(self.client.delete(f'/api/saved/{self.ad.pk}/').status_code, 204)
        self.assertEqual(self.client.get('/api/saved/').data, [])

    def test_two_way_chat_persists_and_outsiders_cannot_read_or_send(self):
        self.signin(self.buyer)
        response = self.client.post('/api/conversations/', {'listing': self.ad.pk})
        self.assertEqual(response.status_code, 201, response.data)
        chat_id = response.data['id']
        self.assertEqual(self.client.post('/api/conversations/', {'listing': self.ad.pk}).data['id'], chat_id)
        path = f'/api/conversations/{chat_id}/messages/'
        response = self.client.post(path, {'text': 'Байгаа юу?', 'sender': self.seller.pk})
        self.assertEqual(response.status_code, 201)
        self.assertTrue(response.data['is_mine'])
        self.assertEqual(Message.objects.get().sender, self.buyer)
        self.signin(self.seller)
        messages = self.client.get(path).data
        self.assertEqual(messages[0]['text'], 'Байгаа юу?')
        self.assertFalse(messages[0]['is_mine'])
        self.assertEqual(self.client.post(path, {'text': 'Байгаа.'}).status_code, 201)
        self.signin(self.buyer)
        chat = self.client.get('/api/workspace/').data['conversations'][0]
        self.assertEqual([message['text'] for message in chat['messages']], ['Байгаа юу?', 'Байгаа.'])
        self.signin(self.stranger)
        self.assertEqual(self.client.get(path).status_code, 404)
        self.assertEqual(self.client.post(path, {'text': 'Hacked'}).status_code, 404)
        self.assertEqual(self.client.get('/api/conversations/').data, [])
        # Different buyers get different conversations about the same listing.
        other = self.client.post('/api/conversations/', {'listing': self.ad.pk})
        self.assertNotEqual(other.data['id'], chat_id)
        self.assertEqual(other.data['messages'], [])

    def test_cannot_message_own_listing_or_send_blank_or_overlong_message(self):
        self.signin(self.seller)
        self.assertEqual(self.client.post('/api/conversations/', {'listing': self.ad.pk}).status_code, 400)
        self.signin(self.buyer)
        chat = self.client.post('/api/conversations/', {'listing': self.ad.pk}).data['id']
        for text in ['', '   ', 'x' * 2001]:
            self.assertEqual(self.client.post(f'/api/conversations/{chat}/messages/', {'text': text}).status_code, 400)

    def test_organization_login_requires_assigned_organization_or_staff(self):
        data = {'email': self.buyer.email, 'password': 'Buyer-strong-451!', 'organization': True}
        self.assertEqual(self.client.post('/api/auth/login/', data, format='json').status_code, 403)
        org = Organization.objects.create(name='Store', category=self.category, address='UB', latitude=47.9, longitude=106.9)
        Profile.objects.update_or_create(user=self.buyer, defaults={'organization': org})
        response = self.client.post('/api/auth/login/', data, format='json')
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data['user']['organization'], org.pk)

    def test_cors_accepts_authorization_header_from_flutter(self):
        response = self.client.options('/api/auth/login/', HTTP_ORIGIN='http://localhost:5173',
                                       HTTP_ACCESS_CONTROL_REQUEST_METHOD='POST',
                                       HTTP_ACCESS_CONTROL_REQUEST_HEADERS='authorization, content-type')
        self.assertEqual(response['Access-Control-Allow-Origin'], 'http://localhost:5173')
        self.assertIn('authorization', response['Access-Control-Allow-Headers'])
