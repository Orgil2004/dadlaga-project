from datetime import timedelta

from django.db import IntegrityError, transaction
from django.db.models import FilteredRelation, Q
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import serializers, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.throttling import UserRateThrottle
from rest_framework.views import APIView

from community.models import Profile, Listing
from community.serializers import ListingSerializer, ProfileSerializer
from organizations.models import Organization, Product
from organizations.serializers import OrganizationSerializer
from .models import Order, Review, QPayInvoice
from .payments import create_invoice, check_invoice, cancel_unpaid_invoice, payment_ready
from .search import text_filter
from .ranking import rank_offers, rank_stores
from .serializers import BusinessSerializer, OfferSerializer, SearchOfferSerializer, OrderSerializer, ReviewSerializer, CreateOrderSerializer, catalog


def own_business(user):
    profile = getattr(user, 'profile', None)
    return profile.organization if profile and profile.organization_id else None


@api_view(['GET'])
@permission_classes([AllowAny])
def search(request):
    query = request.query_params.get('q', '').strip()[:200]
    category = request.query_params.get('category', '').strip()
    location = request.query_params.get('location', '').strip()[:100]
    kind = request.query_params.get('kind', 'all')
    if kind not in ['all', 'organizations', 'products', 'services', 'listings', 'food']:
        raise ValidationError({'kind': 'Хайлтын төрөл буруу байна.'})
    page = serializers.IntegerField(min_value=1, max_value=10000).run_validation(request.query_params.get('page', 1))
    orgs = catalog().alias(search_offers=FilteredRelation('products', condition=Q(products__is_active=True)))
    orgs = text_filter(orgs, ['name', 'category__name', 'description', 'address', 'district', 'keywords',
                              'search_offers__name', 'search_offers__description', 'search_offers__category'], query)
    offers = Product.objects.filter(is_active=True, organization__is_active=True).select_related('organization__category')
    offers = text_filter(offers, ['name', 'category', 'description', 'sizes', 'colors', 'organization__name',
                                  'organization__category__name', 'organization__address', 'organization__district', 'organization__keywords'], query)
    ads = text_filter(Listing.objects.filter(is_active=True).filter(Q(organization__isnull=True) | Q(organization__is_active=True)).select_related('owner', 'category', 'organization'),
                      ['title', 'description', 'address', 'category__name', 'owner__first_name'], query)
    if category and category != 'Бүгд':
        orgs = orgs.filter(category__name=category)
        offers = offers.filter(Q(organization__category__name=category) | Q(category=category))
        ads = ads.filter(category__name=category)
    if location:
        orgs = text_filter(orgs, ['address', 'district'], location, '_location_text')
        offers = text_filter(offers, ['organization__address', 'organization__district'], location, '_location_text')
        ads = text_filter(ads, ['address'], location, '_location_text')
    if kind == 'food':
        food = Q(kind='food') | Q(category__icon='restaurant')
        orgs = orgs.filter(food)
        offers = offers.filter(Q(organization__kind='food') | Q(organization__category__icon='restaurant'))
        ads = ads.filter(category__icon='restaurant')
    offers = rank_offers(offers.select_related('image'))
    groups = {
        'organizations': (rank_stores(orgs.distinct()), OrganizationSerializer),
        'products': (offers.filter(kind='product'), SearchOfferSerializer),
        'services': (offers.filter(kind='service'), SearchOfferSerializer),
        'listings': (ads, ListingSerializer),
    }
    start, end = (page - 1) * 12, page * 12
    result = {'query': query, 'page': page, 'counts': {}, 'has_more': False}
    for group, (queryset, serializer) in groups.items():
        if kind not in ['all', 'food'] and kind != group:
            queryset = queryset.none()
        count = queryset.count()
        result['counts'][group] = count
        result[group] = serializer(queryset[start:end], many=True, context={'request': request}).data
        result['has_more'] |= count > end
    result['total'] = sum(result['counts'].values())
    if page == 1 and kind == 'all' and not query and not location and category in ['', 'Бүгд']:
        serializer_context = {'request': request}
        result['home_vip'] = SearchOfferSerializer(offers.filter(is_vip=True)[:6], many=True, context=serializer_context).data
        result['home_trending'] = SearchOfferSerializer(offers.filter(is_vip=False, recent_orders__gt=0)[:6], many=True, context=serializer_context).data
        result['home_new'] = SearchOfferSerializer(offers.filter(is_vip=False, recent_orders=0)[:6], many=True, context=serializer_context).data
        result['restaurants'] = OrganizationSerializer(rank_stores(catalog().filter(Q(kind='food') | Q(category__icon='restaurant')))[:6], many=True, context=serializer_context).data
    return Response(result)


class BusinessView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        organization = own_business(request.user)
        return Response({
            'organization': BusinessSerializer(organization, context={'request': request}).data if organization else None,
            'qpay_ready': payment_ready(organization.pk) if organization else False,
        })

    @transaction.atomic
    def post(self, request):
        profile, _ = Profile.objects.get_or_create(user=request.user)
        profile = Profile.objects.select_for_update().get(pk=profile.pk)
        if profile.organization_id:
            raise ValidationError('Та байгууллага бүртгүүлсэн байна. Одоо байгаа байгууллагаа засна уу.')
        serializer = BusinessSerializer(data=request.data, context={'request': request})
        serializer.is_valid(raise_exception=True)
        organization = serializer.save(admin_name=request.user.first_name, admin_email=request.user.email)
        profile.organization = organization
        profile.save(update_fields=['organization'])
        request.user.refresh_from_db()
        return Response({'organization': BusinessSerializer(organization, context={'request': request}).data,
                         'user': ProfileSerializer(request.user).data, 'qpay_ready': payment_ready(organization.pk)}, status=201)

    def patch(self, request):
        organization = own_business(request.user)
        if not organization:
            raise ValidationError('Эхлээд байгууллагаа бүртгүүлнэ үү.')
        serializer = BusinessSerializer(organization, data=request.data, partial=True, context={'request': request})
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response({'organization': serializer.data, 'qpay_ready': payment_ready(organization.pk)})


class OfferViewSet(viewsets.ModelViewSet):
    serializer_class = OfferSerializer
    permission_classes = [IsAuthenticated]
    pagination_class = None

    def get_queryset(self):
        organization = own_business(self.request.user)
        return Product.objects.filter(organization=organization) if organization else Product.objects.none()

    def perform_create(self, serializer):
        organization = own_business(self.request.user)
        if not organization or not organization.is_active:
            raise ValidationError('Эхлээд идэвхтэй байгууллагаа бүртгүүлнэ үү.')
        serializer.save(organization=organization)

    def perform_destroy(self, instance):
        instance.is_active = False
        instance.save(update_fields=['is_active'])


def orders_for(user):
    organization = own_business(user)
    condition = Q(customer=user)
    if organization:
        condition |= Q(organization=organization)
    return Order.objects.filter(condition).select_related('organization', 'customer', 'review', 'product', 'invoice')


class OrderView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        orders = orders_for(request.user)
        if request.query_params.get('role') == 'provider':
            organization = own_business(request.user)
            orders = orders.filter(organization=organization) if organization else orders.none()
        else:
            orders = orders.filter(customer=request.user)
        return Response(OrderSerializer(orders, many=True, context={'request': request}).data)

    @transaction.atomic
    def post(self, request):
        serializer = CreateOrderSerializer(data=request.data, context={'request': request})
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        product = Product.objects.select_for_update().get(pk=data.pop('product').pk)
        serializer.validate({**data, 'product': product})
        if not product.is_active or not product.in_stock or not product.organization.is_active:
            raise ValidationError('Энэ бараа, үйлчилгээ одоогоор захиалга авахгүй байна.')
        scheduled = data.get('scheduled_for')
        if product.kind == 'service':
            end = scheduled + timedelta(minutes=product.duration_minutes)
            existing = Order.objects.filter(product=product, status__in=['pending', 'confirmed'], scheduled_for__lt=end)
            if any(item.scheduled_for + timedelta(minutes=item.duration_minutes) > scheduled for item in existing):
                raise ValidationError({'scheduled_for': 'Энэ цаг захиалагдсан байна. Өөр цаг сонгоно уу.'})
        order = Order.objects.create(
            customer=request.user, organization=product.organization, product=product,
            product_name=product.name, kind=product.kind, duration_minutes=product.duration_minutes,
            unit_price=product.price, total_price=product.price * data['quantity'], **data,
        )
        return Response(OrderSerializer(order, context={'request': request}).data, status=201)


class OrderStatusView(APIView):
    permission_classes = [IsAuthenticated]

    @transaction.atomic
    def patch(self, request, order_id):
        order = get_object_or_404(orders_for(request.user).select_for_update(), pk=order_id)
        new_status = request.data.get('status')
        organization = own_business(request.user)
        provider = organization and organization.pk == order.organization_id
        if new_status == 'cancelled':
            if order.status not in ['pending', 'confirmed']:
                raise ValidationError('Энэ захиалгыг цуцлах боломжгүй.')
            cancel_unpaid_invoice(order)
        elif provider and new_status in ['confirmed', 'completed']:
            expected = 'pending' if new_status == 'confirmed' else 'confirmed'
            if order.status != expected:
                raise ValidationError('Захиалгын төлөв энэ үйлдэлд тохирохгүй байна.')
            if order.payment_status != 'paid':
                raise ValidationError('QPay төлбөр баталгаажсаны дараа энэ үйлдлийг хийнэ.')
            if new_status == 'completed':
                order.completed_at = timezone.now()
        else:
            raise ValidationError('Энэ үйлдлийг хийх эрхгүй байна.')
        order.status = new_status
        order.save(update_fields=['status', 'completed_at', 'updated_at'])
        return Response(OrderSerializer(order, context={'request': request}).data)


class ReviewView(APIView):
    permission_classes = [IsAuthenticated]

    @transaction.atomic
    def post(self, request):
        serializer = ReviewSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        order = get_object_or_404(Order.objects.select_for_update(), pk=serializer.validated_data['order'].pk, customer=request.user)
        if order.status != 'completed':
            raise ValidationError('Захиалга гүйцэтгэгдсэний дараа үнэлгээ, сэтгэгдэл үлдээнэ.')
        if Review.objects.filter(order=order).exists():
            raise ValidationError('Энэ захиалгад сэтгэгдэл үлдээсэн байна.')
        review = serializer.save(customer=request.user, organization=order.organization)
        return Response(ReviewSerializer(review).data, status=201)


@api_view(['GET'])
@permission_classes([AllowAny])
def business_reviews(request, organization_id):
    get_object_or_404(Organization, pk=organization_id, is_active=True)
    reviews = Review.objects.filter(organization_id=organization_id, is_public=True).select_related('customer', 'order')
    return Response(ReviewSerializer(reviews, many=True).data)


class PaymentThrottle(UserRateThrottle):
    rate = '12/min'


class InvoiceView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [PaymentThrottle]

    def post(self, request, order_id):
        order = get_object_or_404(Order, pk=order_id, customer=request.user)
        if order.payment_status == 'paid':
            return Response({'paid': True})
        invoice = create_invoice(order)
        return Response({'invoice_id': invoice.invoice_id, 'qr_text': invoice.qr_text,
                         'qr_image': invoice.qr_image, 'urls': invoice.urls, 'amount': str(order.total_price), 'paid': False})


class CheckPaymentView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [PaymentThrottle]

    def post(self, request, order_id):
        order = get_object_or_404(orders_for(request.user), pk=order_id)
        invoice = get_object_or_404(QPayInvoice, order=order)
        return Response({'paid': check_invoice(invoice)})


@api_view(['GET', 'POST'])
@permission_classes([AllowAny])
def qpay_callback(request, callback_token):
    # Notifications are untrusted; QPay's server independently verifies the invoice.
    invoice = get_object_or_404(QPayInvoice, callback_token=callback_token)
    return Response({'paid': check_invoice(invoice)})
