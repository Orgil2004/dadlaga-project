from django.db import transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import serializers
from rest_framework.decorators import api_view, permission_classes
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from organizations.models import Product
from .models import PromotionPlan, Promotion
from .payments import platform_payment_ready
from .promotions import create_promotion_invoice, check_promotion_payment, cancel_promotion
from .views import own_business, PaymentThrottle


class PlanSerializer(serializers.ModelSerializer):
    class Meta:
        model = PromotionPlan
        fields = ['id', 'name', 'price', 'duration_days']


class PromotionSerializer(serializers.ModelSerializer):
    product_name = serializers.CharField(source='product.name', read_only=True)
    status = serializers.SerializerMethodField()
    has_invoice = serializers.SerializerMethodField()

    class Meta:
        model = Promotion
        fields = ['id', 'product', 'product_name', 'plan_name', 'amount', 'duration_days', 'created_at',
                  'paid_at', 'starts_at', 'ends_at', 'status', 'has_invoice']
        read_only_fields = fields

    def get_has_invoice(self, obj):
        return bool(obj.invoice_id)

    def get_status(self, obj):
        if obj.revoked:
            return 'cancelled'
        if not obj.paid_at:
            return 'pending'
        if obj.ends_at <= timezone.now():
            return 'expired'
        return 'scheduled' if obj.starts_at > timezone.now() else 'active'


class CreatePromotionSerializer(serializers.Serializer):
    product = serializers.PrimaryKeyRelatedField(queryset=Product.objects.filter(is_active=True, organization__is_active=True))
    plan = serializers.PrimaryKeyRelatedField(queryset=PromotionPlan.objects.filter(is_active=True))


def own_promotions(user):
    organization = own_business(user)
    return Promotion.objects.filter(product__organization=organization).select_related('product') if organization else Promotion.objects.none()


class PromotionView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        return Response({'plans': PlanSerializer(PromotionPlan.objects.filter(is_active=True), many=True).data,
                         'promotions': PromotionSerializer(own_promotions(request.user), many=True).data,
                         'qpay_ready': platform_payment_ready()})

    @transaction.atomic
    def post(self, request):
        serializer = CreatePromotionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        product, plan = serializer.validated_data['product'], serializer.validated_data['plan']
        organization = own_business(request.user)
        if not organization or organization.pk != product.organization_id:
            raise ValidationError('Зөвхөн өөрийн дэлгүүрийн бараа, үйлчилгээг VIP болгоно.')
        if organization.is_demo:
            raise ValidationError('Жишээ дэлгүүрт бодит VIP төлбөр төлөх боломжгүй.')
        if plan.price < 1 or not 1 <= plan.duration_days <= 365:
            raise ValidationError('VIP багцын үнэ, хугацааны тохиргоог админд шалгуулна уу.')
        Product.objects.select_for_update().get(pk=product.pk)
        pending = Promotion.objects.filter(product=product, paid_at__isnull=True, revoked=False).first()
        if pending:
            if pending.plan_id != plan.pk or pending.amount != plan.price or pending.duration_days != plan.duration_days:
                raise ValidationError('Эхлээд өмнөх VIP хүсэлтийн төлбөрийг төлөх эсвэл цуцална уу.')
            return Response(PromotionSerializer(pending).data)
        promotion = Promotion.objects.create(product=product, purchaser=request.user, plan=plan,
                                              plan_name=plan.name, amount=plan.price, duration_days=plan.duration_days)
        return Response(PromotionSerializer(promotion).data, status=201)


class PromotionInvoiceView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [PaymentThrottle]

    def post(self, request, promotion_id):
        promotion = get_object_or_404(own_promotions(request.user), pk=promotion_id)
        if promotion.paid_at:
            return Response({'paid': True})
        invoice = create_promotion_invoice(promotion)
        return Response({'invoice_id': invoice.invoice_id, 'qr_text': invoice.qr_text,
                         'qr_image': invoice.qr_image, 'urls': invoice.urls, 'amount': str(invoice.amount), 'paid': False})


class PromotionPaymentView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [PaymentThrottle]

    def post(self, request, promotion_id):
        promotion = get_object_or_404(own_promotions(request.user), pk=promotion_id)
        return Response({'paid': check_promotion_payment(promotion)})


class PromotionCancelView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [PaymentThrottle]

    def post(self, request, promotion_id):
        promotion = get_object_or_404(own_promotions(request.user), pk=promotion_id)
        if not cancel_promotion(promotion):
            raise ValidationError('VIP төлбөр төлөгдсөн байна. Цуцлалт, буцаалтыг платформын админтай тохиролцоно уу.')
        return Response({'cancelled': True})


@api_view(['GET', 'POST'])
@permission_classes([AllowAny])
def promotion_callback(request, callback_token):
    promotion = get_object_or_404(Promotion, callback_token=callback_token)
    return Response({'paid': check_promotion_payment(promotion)})
