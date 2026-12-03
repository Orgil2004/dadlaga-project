import uuid
from django.conf import settings
from django.core.validators import MinValueValidator, MaxValueValidator
from django.db import models


class Order(models.Model):
    STATUS_CHOICES = [
        ('pending', 'Хүлээгдэж байгаа'), ('confirmed', 'Баталгаажсан'),
        ('completed', 'Гүйцэтгэсэн'), ('cancelled', 'Цуцалсан'),
    ]
    customer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='orders')
    organization = models.ForeignKey('organizations.Organization', on_delete=models.PROTECT, related_name='orders')
    product = models.ForeignKey('organizations.Product', on_delete=models.PROTECT, related_name='orders')
    product_name = models.CharField(max_length=200)
    kind = models.CharField(max_length=10)
    quantity = models.PositiveIntegerField(default=1, validators=[MinValueValidator(1), MaxValueValidator(99)])
    unit_price = models.DecimalField(max_digits=12, decimal_places=0)
    total_price = models.DecimalField(max_digits=14, decimal_places=0)
    duration_minutes = models.PositiveIntegerField(default=60)
    scheduled_for = models.DateTimeField(null=True, blank=True)
    fulfillment = models.CharField(max_length=10, default='visit', choices=[('visit', 'Очиж авах / үйлчлүүлэх'), ('delivery', 'Хүргэлт')])
    contact_phone = models.CharField(max_length=30)
    address = models.CharField(max_length=500, blank=True)
    notes = models.TextField(max_length=2000, blank=True)
    status = models.CharField(max_length=12, choices=STATUS_CHOICES, default='pending')
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    completed_at = models.DateTimeField(null=True, blank=True)
    payment_status = models.CharField(max_length=10, default='unpaid', choices=[('unpaid', 'Төлөгдөөгүй'), ('paid', 'Төлөгдсөн')])

    class Meta:
        ordering = ['-created_at', '-id']
        constraints = [models.UniqueConstraint(
            fields=['product', 'scheduled_for'],
            condition=models.Q(status__in=['pending', 'confirmed'], kind='service'),
            name='unique_active_service_appointment',
        )]

    def __str__(self):
        return f'HW-{self.pk:06d} · {self.product_name}'


class Review(models.Model):
    order = models.OneToOneField(Order, on_delete=models.PROTECT, related_name='review')
    customer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    organization = models.ForeignKey('organizations.Organization', on_delete=models.PROTECT, related_name='reviews')
    rating = models.PositiveSmallIntegerField(validators=[MinValueValidator(1), MaxValueValidator(5)])
    text = models.TextField(max_length=2000)
    is_public = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at', '-id']
        constraints = [models.CheckConstraint(condition=models.Q(rating__gte=1, rating__lte=5), name='review_rating_between_one_and_five')]

    def __str__(self):
        return f'{self.organization.name} · {self.rating}/5'


class QPayInvoice(models.Model):
    order = models.OneToOneField(Order, on_delete=models.PROTECT, related_name='invoice')
    callback_token = models.UUIDField(default=uuid.uuid4, unique=True, editable=False)
    invoice_id = models.TextField(blank=True)
    qr_text = models.TextField(blank=True)
    qr_image = models.TextField(blank=True)
    urls = models.JSONField(default=list)
    client_fingerprint = models.CharField(max_length=64, blank=True)
    payment_ids = models.JSONField(default=list)
    created_at = models.DateTimeField(auto_now_add=True)
    checked_at = models.DateTimeField(null=True, blank=True)


class PromotionPlan(models.Model):
    name = models.CharField(max_length=100)
    price = models.DecimalField(max_digits=12, decimal_places=0, validators=[MinValueValidator(1)])
    duration_days = models.PositiveSmallIntegerField(validators=[MinValueValidator(1), MaxValueValidator(365)])
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ['price', 'id']

    def __str__(self):
        return f'{self.name} · {self.price} MNT · {self.duration_days} days'


class Promotion(models.Model):
    product = models.ForeignKey('organizations.Product', on_delete=models.PROTECT, related_name='promotions')
    purchaser = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    plan = models.ForeignKey(PromotionPlan, on_delete=models.PROTECT)
    plan_name = models.CharField(max_length=100)
    amount = models.DecimalField(max_digits=12, decimal_places=0, validators=[MinValueValidator(1)])
    duration_days = models.PositiveSmallIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)
    paid_at = models.DateTimeField(null=True, blank=True)
    starts_at = models.DateTimeField(null=True, blank=True)
    ends_at = models.DateTimeField(null=True, blank=True)
    revoked = models.BooleanField(default=False)
    callback_token = models.UUIDField(default=uuid.uuid4, unique=True, editable=False)
    invoice_id = models.TextField(blank=True)
    qr_text = models.TextField(blank=True)
    qr_image = models.TextField(blank=True)
    urls = models.JSONField(default=list)
    client_fingerprint = models.CharField(max_length=64, blank=True)
    payment_ids = models.JSONField(default=list)
    checked_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ['-created_at', '-id']
        constraints = [models.UniqueConstraint(fields=['product'], condition=models.Q(paid_at__isnull=True, revoked=False), name='unique_pending_product_promotion')]
