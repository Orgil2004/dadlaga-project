
from django.core.exceptions import (
    ValidationError as ModelValidationError
)

from rest_framework import serializers
from django.db.models import Avg, Count

from .models import Category, Organization, Product
from community.images import OwnedImageField, image_url_for


class CategorySerializer(serializers.ModelSerializer):

    store_count = serializers.IntegerField(read_only=True, default=0)

    class Meta:
        model = Category
        fields = ['id', 'name', 'icon', 'sort_order', 'store_count']


class ProductSerializer(serializers.ModelSerializer):
    is_vip = serializers.BooleanField(read_only=True, default=False)
    recent_orders = serializers.IntegerField(read_only=True, default=0)
    image = OwnedImageField()

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data['image_url'] = image_url_for(instance.image, instance.image_url, self.context)
        return data

    class Meta:
        model = Product
        fields = '__all__'


class OrganizationSerializer(serializers.ModelSerializer):
    is_vip = serializers.BooleanField(read_only=True, default=False)
    logo_image = OwnedImageField()
    cover_image = OwnedImageField()

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data['logo_image_url'] = image_url_for(instance.logo_image, instance.logo_image_url, self.context)
        data['cover_image_url'] = image_url_for(instance.cover_image, instance.cover_image_url, self.context)
        return data

    products = serializers.SerializerMethodField()
    listings = serializers.SerializerMethodField()
    average_rating = serializers.SerializerMethodField()
    review_count = serializers.SerializerMethodField()

    # Flutter reads the category as its name, so keep it a plain string.
    category = serializers.SlugRelatedField(
        slug_field='name',
        queryset=Category.objects.all()
    )

    category_icon = serializers.CharField(
        source='category.icon',
        read_only=True
    )

    class Meta:
        model = Organization

        # Flutter-ийн өмнөх JSON талбарууд хэвээр
        fields = [
            'id',
            'name',
            'category',
            'category_icon',
            'address',
            'phone',
            'description',
            'latitude',
            'longitude',
            'opening_hours',
            'is_demo',
            'products',
            'listings',
            'kind', 'district', 'keywords', 'cover_image_url', 'logo_image_url', 'logo_image', 'cover_image',
            'verification_status', 'average_rating', 'review_count',
            'is_vip',
        ]

        read_only_fields = [
            'id',
            'products',
            'verification_status', 'average_rating', 'review_count',
        ]

    def _rating(self, obj):
        if not hasattr(obj, '_rating_summary'):
            obj._rating_summary = obj.reviews.filter(is_public=True).aggregate(average=Avg('rating'), count=Count('id'))
        return obj._rating_summary

    def get_average_rating(self, obj):
        value = obj.rating_average if hasattr(obj, 'rating_average') else self._rating(obj)['average']
        return round(value or 0, 1)

    def get_review_count(self, obj):
        value = getattr(obj, 'rating_count', None)
        return value if value is not None else self._rating(obj)['count']

    def get_products(self, obj):
        # The view prefetches only active products; .all() reuses that cache.
        products = obj.products.all()

        return ProductSerializer(
            products,
            many=True, context=self.context
        ).data

    def get_listings(self, obj):
        from community.serializers import ListingSerializer
        return ListingSerializer(obj.listings.filter(is_active=True).select_related('owner', 'category', 'image', 'organization'), many=True, context=self.context).data

    def validate(self, attrs):
        latitude = attrs.get(
            'latitude',
            getattr(self.instance, 'latitude', None)
        )

        longitude = attrs.get(
            'longitude',
            getattr(self.instance, 'longitude', None)
        )

        try:
            Organization(
                latitude=latitude,
                longitude=longitude
            ).clean()

        except ModelValidationError as error:
            raise serializers.ValidationError(
                error.message_dict
                if hasattr(error, 'message_dict')
                else error.messages
            )

        return attrs
