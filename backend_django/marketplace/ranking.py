from datetime import timedelta

from django.db.models import Exists, OuterRef, Subquery, Count, IntegerField, Value
from django.db.models.functions import Coalesce
from django.utils import timezone

from .models import Order, Promotion


def active_promotions():
    now = timezone.now()
    return Promotion.objects.filter(paid_at__isnull=False, revoked=False, starts_at__lte=now, ends_at__gt=now)


def recent_completed_orders():
    now = timezone.now()
    return Order.objects.filter(status='completed', payment_status='paid', completed_at__gte=now - timedelta(days=7), completed_at__lte=now,
                                organization__is_demo=False)


def rank_offers(queryset):
    recent = recent_completed_orders().filter(product_id=OuterRef('pk')).order_by().values('product_id').annotate(total=Count('id')).values('total')
    return queryset.annotate(is_vip=Exists(active_promotions().filter(product_id=OuterRef('pk'))),
                             recent_orders=Coalesce(Subquery(recent, output_field=IntegerField()), Value(0))).order_by('-is_vip', '-recent_orders', '-id')


def rank_stores(queryset):
    return queryset.annotate(is_vip=Exists(active_promotions().filter(product__organization_id=OuterRef('pk')))).order_by('-is_vip', '-verification_status', 'name')
