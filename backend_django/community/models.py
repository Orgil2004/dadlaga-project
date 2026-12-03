from django.conf import settings
from django.core.validators import MinValueValidator, MaxValueValidator
from django.db import models
import uuid


def uploaded_image_path(instance, filename):
    return f'uploads/{instance.owner_id}/{uuid.uuid4().hex}.{filename.rsplit(".", 1)[-1].lower()}'


class UploadedImage(models.Model):
    owner = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL)
    file = models.FileField(upload_to=uploaded_image_path)
    width = models.PositiveIntegerField(default=0)
    height = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return self.file.name


class Profile(models.Model):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='profile')
    phone = models.CharField(max_length=30, blank=True)
    bio = models.CharField(max_length=300, blank=True)
    organization = models.ForeignKey('organizations.Organization', null=True, blank=True, on_delete=models.SET_NULL)

    def __str__(self):
        return self.user.get_username()


class Listing(models.Model):
    organization = models.ForeignKey('organizations.Organization', null=True, blank=True, on_delete=models.SET_NULL, related_name='listings')
    kind = models.CharField(max_length=20, default='goods', choices=[
        ('goods', 'Бараа'), ('service', 'Үйлчилгээ'), ('property', 'Үл хөдлөх'),
        ('job', 'Ажлын байр'), ('vehicle', 'Тээврийн хэрэгсэл'), ('other', 'Бусад'),
    ])
    negotiable = models.BooleanField(default=False)
    image_url = models.URLField(max_length=1000, blank=True)
    image = models.ForeignKey(UploadedImage, null=True, blank=True, on_delete=models.SET_NULL, related_name='+')
    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='listings')
    category = models.ForeignKey('organizations.Category', on_delete=models.PROTECT, related_name='listings')
    title = models.CharField(max_length=150)
    price = models.BigIntegerField(null=True, blank=True, validators=[MinValueValidator(1), MaxValueValidator(999999999999)])
    address = models.CharField(max_length=150)
    description = models.TextField(max_length=2000)
    latitude = models.FloatField(validators=[MinValueValidator(-90), MaxValueValidator(90)])
    longitude = models.FloatField(validators=[MinValueValidator(-180), MaxValueValidator(180)])
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at', '-id']

    def __str__(self):
        return self.title


class SavedListing(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='saved_listings')
    listing = models.ForeignKey(Listing, on_delete=models.CASCADE)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['user', 'listing'], name='unique_saved_listing')]


class Conversation(models.Model):
    listing = models.ForeignKey(Listing, on_delete=models.CASCADE, related_name='conversations')
    buyer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='conversations')
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-id']
        constraints = [models.UniqueConstraint(fields=['listing', 'buyer'], name='unique_listing_buyer_conversation')]


class Message(models.Model):
    conversation = models.ForeignKey(Conversation, on_delete=models.CASCADE, related_name='messages')
    sender = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    text = models.CharField(max_length=2000)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['created_at', 'id']
