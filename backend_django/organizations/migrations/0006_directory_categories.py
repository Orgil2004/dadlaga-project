from django.db import migrations


CATEGORIES = [
    ('Хоол, кафе', 'restaurant'), ('Хүнс', 'grocery'), ('Гоо сайхан, үсчин', 'spa'),
    ('Авто үйлчилгээ', 'car'), ('Компьютер, утас засвар', 'devices'), ('Барилга, засвар', 'handyman'),
    ('Эрүүл мэнд', 'other'), ('Эм, эмийн сан', 'other'), ('Боловсрол, сургалт', 'book'),
    ('Үл хөдлөх', 'chair'), ('Ажлын байр', 'other'), ('Тээврийн хэрэгсэл', 'car'),
    ('Аялал, амралт', 'other'), ('Зочид буудал', 'chair'), ('Хүргэлт, тээвэр', 'car'),
    ('Ном, бичиг хэрэг', 'book'), ('Хүүхэд', 'child'), ('Амьтан', 'pets'),
    ('Цэвэрлэгээ', 'handyman'), ('Хууль, зөвлөгөө', 'other'), ('Санхүү, даатгал', 'other'),
    ('Үзвэр, арга хэмжээ', 'other'), ('Хөдөө аж ахуй', 'grocery'), ('Бусад', 'other'),
]


def forwards(apps, schema_editor):
    Category = apps.get_model('organizations', 'Category')
    for index, (name, icon) in enumerate(CATEGORIES, start=7):
        Category.objects.get_or_create(name=name, defaults={'icon': icon, 'sort_order': index * 10})


class Migration(migrations.Migration):
    dependencies = [('organizations', '0005_organization_cover_image_url_organization_district_and_more')]
    operations = [migrations.RunPython(forwards, migrations.RunPython.noop)]
