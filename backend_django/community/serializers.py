import math

from django.contrib.auth import get_user_model, password_validation
from django.core.exceptions import ValidationError
from django.db import transaction
from rest_framework import serializers

from organizations.models import Category
from .models import Profile, Listing, Conversation, Message
from .images import OwnedImageField, image_url_for

User = get_user_model()


class ProfileSerializer(serializers.ModelSerializer):
    name = serializers.CharField(source='first_name', max_length=80)
    phone = serializers.CharField(source='profile.phone', max_length=30, allow_blank=True, required=False)
    bio = serializers.CharField(source='profile.bio', max_length=300, allow_blank=True, required=False)
    organization = serializers.IntegerField(source='profile.organization_id', read_only=True, allow_null=True)

    class Meta:
        model = User
        fields = ['id', 'name', 'email', 'phone', 'bio', 'is_staff', 'organization']
        read_only_fields = ['id', 'email', 'is_staff', 'organization']

    @transaction.atomic
    def update(self, instance, validated_data):
        profile_data = validated_data.pop('profile', {})
        instance = super().update(instance, validated_data)
        profile, _ = Profile.objects.get_or_create(user=instance)
        for field, value in profile_data.items():
            setattr(profile, field, value)
        profile.save()
        return instance


class RegisterSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=80)
    email = serializers.EmailField(max_length=150)
    password = serializers.CharField(write_only=True, trim_whitespace=False)

    def validate_email(self, value):
        value = value.strip().lower()
        if User.objects.filter(username__iexact=value).exists() or User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError('Энэ имэйлээр бүртгэл үүссэн байна.')
        return value

    def validate(self, attrs):
        user = User(username=attrs['email'], email=attrs['email'], first_name=attrs['name'])
        try:
            password_validation.validate_password(attrs['password'], user)
        except ValidationError as error:
            raise serializers.ValidationError({'password': error.messages})
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        user = User.objects.create_user(username=validated_data['email'], email=validated_data['email'],
                                        first_name=validated_data['name'], password=validated_data['password'])
        Profile.objects.create(user=user)
        return user


class ListingSerializer(serializers.ModelSerializer):
    seller_id = serializers.IntegerField(source='owner_id', read_only=True)
    organization = serializers.SerializerMethodField()
    organization_name = serializers.SerializerMethodField()
    organization_address = serializers.SerializerMethodField()
    image = OwnedImageField()

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data['image_url'] = image_url_for(instance.image, instance.image_url, self.context)
        return data
    category = serializers.SlugRelatedField(slug_field='name', queryset=Category.objects.filter(is_active=True))
    owner = serializers.SerializerMethodField()
    isMine = serializers.SerializerMethodField()

    class Meta:
        model = Listing
        fields = ['id', 'title', 'category', 'price', 'address', 'description', 'owner', 'latitude', 'longitude', 'isMine', 'kind', 'negotiable', 'image_url', 'image', 'seller_id', 'organization', 'organization_name', 'organization_address']
        read_only_fields = ['id', 'owner', 'isMine']

    def get_owner(self, obj):
        return obj.owner.first_name or 'Худалдагч'

    def get_organization(self, obj):
        return obj.organization_id if obj.organization_id and obj.organization.is_active else None

    def get_organization_name(self, obj):
        return obj.organization.name if self.get_organization(obj) else ''

    def get_organization_address(self, obj):
        return obj.organization.address if self.get_organization(obj) else ''

    def get_isMine(self, obj):
        return obj.owner_id == self.context['request'].user.pk

    def validate(self, attrs):
        negotiable = attrs.get('negotiable', getattr(self.instance, 'negotiable', False))
        price = attrs.get('price', getattr(self.instance, 'price', None))
        if not negotiable and price is None:
            raise serializers.ValidationError({'price': 'Үнийг оруулах эсвэл үнэ тохиролцоно гэж сонгоно уу.'})
        if negotiable:
            attrs['price'] = None
        for field in ['latitude', 'longitude']:
            if field in attrs and not math.isfinite(attrs[field]):
                raise serializers.ValidationError({field: 'Бодит координат оруулна уу.'})
        return attrs


class MessageSerializer(serializers.ModelSerializer):
    sender_name = serializers.SerializerMethodField()
    is_mine = serializers.SerializerMethodField()

    class Meta:
        model = Message
        fields = ['id', 'text', 'sender_name', 'is_mine', 'created_at']
        read_only_fields = ['id', 'sender_name', 'is_mine', 'created_at']

    def get_sender_name(self, obj):
        return obj.sender.first_name or obj.sender.get_username()

    def get_is_mine(self, obj):
        return obj.sender_id == self.context['request'].user.pk


class ConversationSerializer(serializers.ModelSerializer):
    listing = ListingSerializer(read_only=True)
    messages = MessageSerializer(many=True, read_only=True)
    other_name = serializers.SerializerMethodField()

    class Meta:
        model = Conversation
        fields = ['id', 'listing', 'other_name', 'messages']

    def get_other_name(self, obj):
        other = obj.buyer if obj.listing.owner_id == self.context['request'].user.pk else obj.listing.owner
        return other.first_name or other.get_username()
