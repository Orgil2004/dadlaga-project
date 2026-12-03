from django.db.models import Avg, Count, Prefetch, Q
from django.utils import timezone
from rest_framework import serializers

from organizations.models import Category, Organization, Product
from organizations.serializers import OrganizationSerializer, ProductSerializer
from .models import Order, Review
from .ranking import rank_offers


def catalog():
    return Organization.objects.filter(is_active=True).select_related('category', 'logo_image', 'cover_image').annotate(
        rating_average=Avg('reviews__rating', filter=Q(reviews__is_public=True)),
        rating_count=Count('reviews', filter=Q(reviews__is_public=True), distinct=True),
    ).prefetch_related(Prefetch('products', queryset=rank_offers(Product.objects.filter(is_active=True).select_related('image'))))


class BusinessSerializer(OrganizationSerializer):
    category = serializers.SlugRelatedField(slug_field='name', queryset=Category.objects.filter(is_active=True))
    phone = serializers.RegexField(r'^\+?[0-9 -]{8,20}$', max_length=20)

    class Meta(OrganizationSerializer.Meta):
        read_only_fields = OrganizationSerializer.Meta.read_only_fields + ['is_demo']


class OfferSerializer(ProductSerializer):
    class Meta(ProductSerializer.Meta):
        read_only_fields = ['id', 'organization']


class SearchOfferSerializer(ProductSerializer):
    organization_name = serializers.CharField(source='organization.name', read_only=True)
    organization_address = serializers.CharField(source='organization.address', read_only=True)
    organization_category = serializers.CharField(source='organization.category.name', read_only=True)
    organization_is_demo = serializers.BooleanField(source='organization.is_demo', read_only=True)


class ReviewSerializer(serializers.ModelSerializer):
    customer_name = serializers.CharField(source='customer.first_name', read_only=True)
    product_name = serializers.CharField(source='order.product_name', read_only=True)

    class Meta:
        model = Review
        fields = ['id', 'order', 'rating', 'text', 'customer_name', 'product_name', 'created_at']
        read_only_fields = ['id', 'customer_name', 'product_name', 'created_at']


class OrderSerializer(serializers.ModelSerializer):
    organization_name = serializers.CharField(source='organization.name', read_only=True)
    organization_phone = serializers.CharField(source='organization.phone', read_only=True)
    organization_address = serializers.CharField(source='organization.address', read_only=True)
    customer_name = serializers.CharField(source='customer.first_name', read_only=True)
    review = ReviewSerializer(read_only=True)
    is_provider = serializers.SerializerMethodField()
    can_review = serializers.SerializerMethodField()
    reference = serializers.SerializerMethodField()
    has_invoice = serializers.SerializerMethodField()

    class Meta:
        model = Order
        fields = ['id', 'reference', 'product', 'product_name', 'kind', 'organization', 'organization_name',
                  'organization_phone', 'organization_address', 'customer_name', 'quantity', 'unit_price',
                  'total_price', 'duration_minutes', 'scheduled_for', 'fulfillment', 'contact_phone', 'address',
                  'notes', 'status', 'payment_status', 'created_at', 'completed_at', 'review', 'can_review', 'is_provider', 'has_invoice']
        read_only_fields = fields

    def get_reference(self, obj):
        return f'HW-{obj.pk:06d}'

    def get_has_invoice(self, obj):
        return hasattr(obj, 'invoice') and bool(obj.invoice.invoice_id)

    def get_is_provider(self, obj):
        profile = getattr(self.context['request'].user, 'profile', None)
        return bool(profile and profile.organization_id == obj.organization_id)

    def get_can_review(self, obj):
        return obj.customer_id == self.context['request'].user.pk and obj.status == 'completed' and not hasattr(obj, 'review')


class CreateOrderSerializer(serializers.Serializer):
    product = serializers.PrimaryKeyRelatedField(queryset=Product.objects.filter(is_active=True, organization__is_active=True).select_related('organization'))
    quantity = serializers.IntegerField(min_value=1, max_value=99, default=1)
    scheduled_for = serializers.DateTimeField(required=False, allow_null=True)
    fulfillment = serializers.ChoiceField(choices=['visit', 'delivery'], default='visit')
    contact_phone = serializers.RegexField(r'^\+?[0-9 -]{8,20}$', max_length=30)
    address = serializers.CharField(max_length=500, required=False, allow_blank=True, default='')
    notes = serializers.CharField(max_length=2000, required=False, allow_blank=True, default='')

    def validate(self, attrs):
        product = attrs['product']
        if product.organization.is_demo:
            raise serializers.ValidationError('Жишээ байгууллагад бодит захиалга өгөх боломжгүй.')
        if not product.in_stock:
            raise serializers.ValidationError('Энэ бараа, үйлчилгээ одоогоор захиалга авахгүй байна.')
        profile = getattr(self.context['request'].user, 'profile', None)
        if profile and profile.organization_id == product.organization_id:
            raise serializers.ValidationError('Өөрийн байгууллагад захиалга өгөх боломжгүй.')
        scheduled = attrs.get('scheduled_for')
        if product.kind == 'service':
            if not scheduled:
                raise serializers.ValidationError({'scheduled_for': 'Үйлчлүүлэх огноо, цагаа сонгоно уу.'})
            if attrs['quantity'] != 1 or attrs['fulfillment'] != 'visit':
                raise serializers.ValidationError('Үйлчилгээг нэг цагийн захиалгаар, очиж үйлчлүүлэх хэлбэрээр захиална.')
        if scheduled and scheduled <= timezone.now():
            raise serializers.ValidationError({'scheduled_for': 'Ирээдүйн огноо, цаг сонгоно уу.'})
        if attrs['fulfillment'] == 'delivery' and not attrs['address'].strip():
            raise serializers.ValidationError({'address': 'Хүргүүлэх хаягаа оруулна уу.'})
        return attrs
