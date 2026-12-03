from django.core.management.base import BaseCommand
from organizations.models import Category, Organization, Product


class Command(BaseCommand):
    help = 'Add clearly labelled examples; no real contacts or payments.'

    def handle(self, *args, **options):
        examples = [
            ('Компьютер засвар', 'Компьютер, утас засвар', 'Оношилгоо, компьютер засвар', 20000, 30, 'Баянзүрх', 47.918, 106.938),
            ('Үсчин, гоо сайхан', 'Гоо сайхан, үсчин', 'Үс засах үйлчилгээ', 25000, 45, 'Сүхбаатар', 47.923, 106.917),
            ('Авто үйлчилгээ', 'Авто үйлчилгээ', 'Автомашины оношилгоо', 35000, 60, 'Баянгол', 47.911, 106.888),
            ('Хоол, кафе', 'Хоол, кафе', 'Өдрийн хоол', 18000, 30, 'Хан-Уул', 47.899, 106.912),
            ('Сургалтын төв', 'Боловсрол, сургалт', 'Англи хэлний ганцаарчилсан сургалт', 40000, 60, 'Чингэлтэй', 47.930, 106.901),
        ]
        for name, category_name, offer, price, duration, district, lat, lon in examples:
            category = Category.objects.get(name=category_name)
            business, _ = Organization.objects.get_or_create(name=f'Жишээ — {name}', is_demo=True,
                defaults={'category': category, 'address': f'Улаанбаатар, {district} — жишээ байршил',
                          'district': district, 'latitude': lat, 'longitude': lon,
                          'kind': 'food' if category_name == 'Хоол, кафе' else 'service',
                          'description': 'Аппын ажиллагааг харуулах жишээ мэдээлэл. Бодит байгууллага биш, захиалга авахгүй.',
                          'opening_hours': 'Жишээ хуваарь: 09:00–18:00', 'keywords': f'{name} {offer}'})
            Product.objects.get_or_create(organization=business, name=offer,
                defaults={'category': category_name, 'price': price,
                          'kind': 'product' if category_name == 'Хоол, кафе' else 'service',
                          'duration_minutes': duration, 'description': 'Жишээ бараа, үйлчилгээ. Бодит захиалга авахгүй.'})
        self.stdout.write(self.style.SUCCESS('5 labelled demo businesses ready. No customer accounts or live payments created.'))
