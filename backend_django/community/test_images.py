import io
import tempfile
from pathlib import Path

from PIL import Image
from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, override_settings
from rest_framework.test import APIClient

from organizations.models import Category
from .models import UploadedImage


class ImageUploadTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.owner = get_user_model().objects.create_user('photo-owner', first_name='Owner')
        cls.other = get_user_model().objects.create_user('photo-other')
        cls.category, _ = Category.objects.get_or_create(name='Photo category')

    def setUp(self):
        cache.clear()
        self.directory = tempfile.TemporaryDirectory(prefix='haanave-image-tests-')
        self.addCleanup(self.directory.cleanup)
        setting = override_settings(MEDIA_ROOT=Path(self.directory.name))
        setting.enable()
        self.addCleanup(setting.disable)
        self.client = APIClient()
        self.client.force_authenticate(self.owner)

    def photo(self, kind='PNG'):
        output = io.BytesIO()
        Image.new('RGB', (20, 12), 'indigo').save(output, format=kind)
        return SimpleUploadedFile('../../logo.anything', output.getvalue(), content_type='application/octet-stream')

    def upload(self):
        response = self.client.post('/api/images/', {'file': self.photo()}, format='multipart')
        self.assertEqual(response.status_code, 201, response.data)
        return response.data

    def business(self, **extra):
        return {'name': 'Photo shop', 'category': self.category.name, 'address': 'UB',
                'phone': '99112233', 'latitude': 47.9, 'longitude': 106.9, **extra}

    def listing(self, **extra):
        return {'title': 'Camera', 'category': self.category.name, 'price': 50000, 'address': 'UB',
                'description': 'Photo ad', 'latitude': 47.9, 'longitude': 106.9, **extra}

    def test_upload_requires_login_and_stores_verified_bytes_with_safe_name(self):
        self.client.force_authenticate(None)
        self.assertEqual(self.client.post('/api/images/', {'file': self.photo()}, format='multipart').status_code, 401)
        self.client.force_authenticate(self.owner)
        for kind in ['PNG', 'JPEG', 'WEBP']:
            response = self.client.post('/api/images/', {'file': self.photo(kind)}, format='multipart')
            self.assertEqual(response.status_code, 201, response.data)
            image = UploadedImage.objects.get(pk=response.data['id'])
            self.assertEqual((image.width, image.height, image.owner), (20, 12, self.owner))
            self.assertTrue(image.file.name.startswith(f'uploads/{self.owner.pk}/'))
            self.assertNotIn('..', image.file.name)
            self.assertEqual(response.data['url'], 'http://testserver' + image.file.url)
            with image.file.open('rb') as stored, Image.open(stored) as decoded:
                self.assertEqual(decoded.size, (20, 12))

    @override_settings(DEBUG=False)
    def test_registered_photos_are_served_without_debug_and_with_web_cors(self):
        data = self.upload()
        self.client.force_authenticate(None)
        response = self.client.get(data['url'], HTTP_ORIGIN='http://localhost:5173')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response['Content-Type'], 'image/png')
        self.assertEqual(response['Access-Control-Allow-Origin'], 'http://localhost:5173')
        with Image.open(io.BytesIO(b''.join(response.streaming_content))) as photo:
            self.assertEqual(photo.size, (20, 12))
        self.assertEqual(self.client.get('/media/demo/image-prompts.json').status_code, 404)
        self.assertEqual(self.client.get('/media/not-registered.png').status_code, 404)

    def test_rejects_disguised_corrupt_and_oversized_files(self):
        for content in [b'<svg xmlns="http://www.w3.org/2000/svg"></svg>', b'\x89PNG\r\n\x1a\ntruncated', b'x' * (5 * 1024 * 1024 + 1)]:
            response = self.client.post('/api/images/', {'file': SimpleUploadedFile('photo.jpg', content, content_type='image/jpeg')}, format='multipart')
            self.assertEqual(response.status_code, 400, response.data)
        self.assertFalse(UploadedImage.objects.exists())

    def test_photos_survive_business_offer_listing_and_public_search_roundtrip(self):
        uploaded = self.upload()
        image_id, url = uploaded['id'], uploaded['url']
        business = self.client.post('/api/business/', self.business(logo_image=image_id, cover_image=image_id), format='json')
        self.assertEqual(business.status_code, 201, business.data)
        self.assertEqual(business.data['organization']['logo_image_url'], url)
        offer = self.client.post('/api/business/offers/', {'name': 'Camera', 'price': '50000', 'image': image_id}, format='json')
        self.assertEqual(offer.status_code, 201, offer.data)
        self.assertEqual(offer.data['image_url'], url)
        ad = self.client.post('/api/listings/', self.listing(image=image_id), format='json')
        self.assertEqual(ad.status_code, 201, ad.data)
        self.assertEqual(ad.data['image_url'], url)
        self.client.force_authenticate(None)
        public = self.client.get(f"/api/organizations/{business.data['organization']['id']}/").data
        self.assertEqual(public['products'][0]['image_url'], url)
        self.assertEqual(public['logo_image_url'], url)
        result = self.client.get('/api/search/?q=Camera').data
        self.assertEqual(result['products'][0]['image_url'], url)
        self.assertEqual(result['listings'][0]['image_url'], url)

    def test_another_user_cannot_attach_someone_elses_upload(self):
        image_id = self.upload()['id']
        self.client.force_authenticate(self.other)
        business = self.client.post('/api/business/', self.business(logo_image=image_id), format='json')
        self.assertEqual(business.status_code, 400)
        self.assertIn('logo_image', business.data)
        self.assertEqual(self.client.post('/api/business/', self.business(), format='json').status_code, 201)
        offer = self.client.post('/api/business/offers/', {'name': 'Camera', 'price': '100', 'image': image_id}, format='json')
        self.assertEqual(offer.status_code, 400)
        self.assertIn('image', offer.data)
        ad = self.client.post('/api/listings/', self.listing(image=image_id), format='json')
        self.assertEqual(ad.status_code, 400)
        self.assertIn('image', ad.data)
