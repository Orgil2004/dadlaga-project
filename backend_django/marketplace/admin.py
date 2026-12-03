from django.contrib import admin
from .models import Order, Review, QPayInvoice, PromotionPlan, Promotion


@admin.register(Order)
class OrderAdmin(admin.ModelAdmin):
    list_display = ['id', 'product_name', 'organization', 'customer', 'total_price', 'status', 'payment_status', 'scheduled_for']
    list_filter = ['status', 'payment_status', 'kind', 'organization']
    search_fields = ['product_name', 'customer__email', 'organization__name', 'contact_phone']
    # Prices and payment status can only be written by server-side verification.
    readonly_fields = [field.name for field in Order._meta.fields]

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(Review)
class ReviewAdmin(admin.ModelAdmin):
    list_display = ['organization', 'customer', 'rating', 'is_public', 'created_at']
    list_filter = ['rating', 'is_public']
    list_editable = ['is_public']
    readonly_fields = ['order', 'customer', 'organization', 'rating', 'text', 'created_at']

    def has_add_permission(self, request):
        return False


@admin.register(QPayInvoice)
class InvoiceAdmin(admin.ModelAdmin):
    list_display = ['order', 'created_at', 'checked_at']
    readonly_fields = [field.name for field in QPayInvoice._meta.fields]

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(PromotionPlan)
class PromotionPlanAdmin(admin.ModelAdmin):
    list_display = ['name', 'price', 'duration_days', 'is_active']
    list_editable = ['price', 'duration_days', 'is_active']


@admin.register(Promotion)
class PromotionAdmin(admin.ModelAdmin):
    list_display = ['id', 'product', 'plan_name', 'amount', 'paid_at', 'starts_at', 'ends_at', 'revoked']
    list_filter = ['revoked', 'plan']
    search_fields = ['product__name', 'product__organization__name', 'purchaser__username']
    readonly_fields = [field.name for field in Promotion._meta.fields if field.name != 'revoked']

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False
