import json

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from PIL import Image

from community.models import UploadedImage
from organizations.models import Product, Organization


class Command(BaseCommand):
    help = 'Attach generated sample photos to existing demo businesses and offers only.'

    @transaction.atomic
    def handle(self, *args, **options):
        root = settings.MEDIA_ROOT / 'demo'
        manifest = root / 'image-prompts.json'
        if not manifest.is_file():
            raise CommandError(f'Demo photos are missing: {manifest}')
        count = 0
        for entry in json.loads(manifest.read_text(encoding='utf-8')):
            filename = 'demo/' + entry['file']
            if not (settings.MEDIA_ROOT / filename).is_file():
                raise CommandError(f'Missing photo: {filename}')
            with Image.open(settings.MEDIA_ROOT / filename) as photo:
                width, height = photo.size
            for product in Product.objects.filter(organization__is_demo=True, name=entry['product']):
                if product.image_id or product.image_url:
                    continue
                image, _ = UploadedImage.objects.get_or_create(file=filename, owner=None,
                                                              defaults={'width': width, 'height': height})
                product.image = image
                product.save(update_fields=['image'])
                count += 1
        for organization in Organization.objects.filter(is_demo=True):
            products = organization.products.filter(image__isnull=False).order_by('id')
            # Preserve the training-pants cover requested for Active sports.
            featured = products.filter(name='Бэлтгэлийн өмд').first() or products.first()
            if not featured:
                continue
            fields = []
            for kind in ['logo', 'cover']:
                image = products.first().image if kind == 'logo' else featured.image
                if not getattr(organization, kind + '_image_id') and not getattr(organization, kind + '_image_url'):
                    setattr(organization, kind + '_image', image)
                    fields.append(kind + '_image')
            if fields:
                organization.save(update_fields=fields)
        self.stdout.write(self.style.SUCCESS(f'Added photos to {count} demo offers. Existing photos preserved.'))
