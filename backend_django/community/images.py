import warnings
from pathlib import Path

from PIL import Image, UnidentifiedImageError
from django.http import FileResponse, Http404
from django.shortcuts import get_object_or_404
from rest_framework import serializers
from rest_framework.parsers import MultiPartParser, FormParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.throttling import UserRateThrottle
from rest_framework.views import APIView

from .models import UploadedImage


def public_image_file(request, filename):
    # Only registered marketplace photos are public, in both debug and production.
    image = get_object_or_404(UploadedImage, file=filename)
    content_type = {'.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp'}.get(Path(filename).suffix.lower())
    if not content_type:
        raise Http404
    try:
        response = FileResponse(image.file.open('rb'), content_type=content_type)
    except FileNotFoundError:
        raise Http404
    response['Cache-Control'] = 'public, max-age=3600'
    response['X-Content-Type-Options'] = 'nosniff'
    return response


def image_url_for(image, fallback, context):
    if not image or not image.file:
        return fallback
    url = image.file.url
    request = context.get('request')
    return request.build_absolute_uri(url) if request else url


class OwnedImageField(serializers.PrimaryKeyRelatedField):
    def __init__(self, **kwargs):
        super().__init__(queryset=UploadedImage.objects.all(), required=False, allow_null=True, **kwargs)

    def to_internal_value(self, data):
        image = super().to_internal_value(data)
        user = getattr(self.context.get('request'), 'user', None)
        if not user or not user.is_authenticated or (not user.is_staff and image.owner_id != user.pk):
            raise serializers.ValidationError('Зөвхөн өөрийн оруулсан зургийг сонгоно уу.')
        return image


class ImageUploadThrottle(UserRateThrottle):
    rate = '30/hour'


class ImageUploadView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = [MultiPartParser, FormParser]
    throttle_classes = [ImageUploadThrottle]

    def post(self, request):
        file = request.FILES.get('file')
        if not file:
            raise serializers.ValidationError({'file': 'Зургаа сонгоно уу.'})
        if not 0 < file.size <= 5 * 1024 * 1024:
            raise serializers.ValidationError({'file': 'Зургийн хэмжээ 5 МБ-аас ихгүй байна.'})
        try:
            with warnings.catch_warnings():
                warnings.simplefilter('error', Image.DecompressionBombWarning)
                with Image.open(file) as photo:
                    kind, width, height = photo.format, *photo.size
                    if kind not in ['PNG', 'JPEG', 'WEBP'] or width * height > 25_000_000:
                        raise ValueError('unsupported image')
                    photo.verify()
                file.seek(0)
                with Image.open(file) as photo:
                    photo.load()
        except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError, Image.DecompressionBombWarning):
            raise serializers.ValidationError({'file': 'Бүрэн, зөв PNG, JPG эсвэл WebP зураг оруулна уу (25 МП хүртэл).'})
        file.seek(0)
        file.name = 'photo.' + {'PNG': 'png', 'JPEG': 'jpg', 'WEBP': 'webp'}[kind]
        image = UploadedImage(owner=request.user, width=width, height=height)
        image.file.save(file.name, file, save=False)
        try:
            image.save()
        except Exception:
            image.file.delete(save=False)
            raise
        return Response({'id': image.pk, 'url': image_url_for(image, '', {'request': request}),
                         'width': width, 'height': height}, status=201)
