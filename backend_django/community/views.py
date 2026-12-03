from django.contrib.auth import authenticate, get_user_model
from django.db import IntegrityError
from django.db.models import Q, Prefetch
from django.shortcuts import get_object_or_404
from rest_framework import status, viewsets
from rest_framework.authtoken.models import Token
from rest_framework.decorators import api_view, permission_classes, throttle_classes
from rest_framework.permissions import AllowAny, IsAuthenticated, IsAuthenticatedOrReadOnly, BasePermission, SAFE_METHODS
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle
from rest_framework.views import APIView

from .models import Profile, Listing, SavedListing, Conversation, Message
from .serializers import RegisterSerializer, ProfileSerializer, ListingSerializer, ConversationSerializer, MessageSerializer


class AuthRateThrottle(AnonRateThrottle):
    rate = '20/min'


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([AuthRateThrottle])
def register(request):
    serializer = RegisterSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    try:
        user = serializer.save()
    except IntegrityError:
        return Response({'email': ['Энэ имэйлээр бүртгэл үүссэн байна.']}, status=400)
    return Response(ProfileSerializer(user).data, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([AuthRateThrottle])
def login(request):
    identifier = str(request.data.get('email', '')).strip()
    password = request.data.get('password', '')
    if not isinstance(password, str):
        return Response({'detail': 'Нууц үг оруулна уу.'}, status=400)
    User = get_user_model()
    candidate = User.objects.filter(Q(email__iexact=identifier) | Q(username__iexact=identifier)).order_by('id').first() if identifier else None
    user = authenticate(request, username=candidate.username if candidate else identifier, password=password)
    if user is None:
        return Response({'detail': 'Имэйл эсвэл нууц үг буруу байна.'}, status=400)
    profile, _ = Profile.objects.get_or_create(user=user)
    if request.data.get('organization') and not (user.is_staff or profile.organization_id):
        return Response({'detail': 'Байгууллагын эрхтэй бүртгэлээр нэвтэрнэ үү.'}, status=403)
    token, _ = Token.objects.get_or_create(user=user)
    return Response({'token': token.key, 'user': ProfileSerializer(user).data})


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def logout(request):
    Token.objects.filter(user=request.user).delete()
    return Response(status=204)


@api_view(['GET', 'PATCH'])
@permission_classes([IsAuthenticated])
def me(request):
    Profile.objects.get_or_create(user=request.user)
    serializer = ProfileSerializer(request.user, data=request.data, partial=True) if request.method == 'PATCH' else ProfileSerializer(request.user)
    if request.method == 'PATCH':
        serializer.is_valid(raise_exception=True)
        serializer.save()
    return Response(serializer.data)


class IsOwnerOrReadOnly(BasePermission):
    def has_object_permission(self, request, view, obj):
        return request.method in SAFE_METHODS or obj.owner_id == request.user.pk


def visible_listings(user):
    return Listing.objects.filter((Q(is_active=True) & (Q(organization__isnull=True) | Q(organization__is_active=True))) | Q(owner_id=user.pk)).select_related('owner', 'category', 'organization', 'image')


def conversations_for(user):
    return Conversation.objects.filter(Q(buyer=user) | Q(listing__owner=user)).select_related(
        'buyer', 'listing__owner', 'listing__category'
    ).prefetch_related(Prefetch('messages', queryset=Message.objects.select_related('sender')))


class ListingViewSet(viewsets.ModelViewSet):
    serializer_class = ListingSerializer
    permission_classes = [IsAuthenticatedOrReadOnly, IsOwnerOrReadOnly]
    pagination_class = None

    def get_queryset(self):
        return visible_listings(self.request.user)

    def perform_create(self, serializer):
        profile = getattr(self.request.user, 'profile', None)
        organization = profile.organization if profile and profile.organization_id and profile.organization.is_active else None
        serializer.save(owner=self.request.user, organization=organization)


@api_view(['GET'])
@permission_classes([AllowAny])
def seller_store(request, user_id):
    user = get_object_or_404(get_user_model(), pk=user_id, is_active=True)
    ads = visible_listings(user).filter(owner=user, is_active=True).filter(Q(organization__isnull=True) | Q(organization__is_active=True))
    profile = getattr(user, 'profile', None)
    organization = profile.organization if profile and profile.organization_id and profile.organization.is_active else None
    if not ads.exists() and not organization and request.user.pk != user.pk:
        from django.http import Http404
        raise Http404
    return Response({'id': user.pk, 'name': user.first_name or 'Худалдагч',
                     'organization': organization.pk if organization else None,
                     'organization_name': organization.name if organization else '',
                     'organization_address': organization.address if organization else '',
                     'listings': ListingSerializer(ads, many=True, context={'request': request}).data})


class SavedView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        return Response(list(SavedListing.objects.filter(user=request.user, listing__is_active=True).values_list('listing_id', flat=True)))

    def post(self, request):
        from rest_framework import serializers
        field = serializers.IntegerField(min_value=1)
        listing_id = field.run_validation(request.data.get('listing'))
        listing = get_object_or_404(visible_listings(request.user), pk=listing_id)
        SavedListing.objects.get_or_create(user=request.user, listing=listing)
        return Response({'listing': listing.pk}, status=201)


class SavedDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def delete(self, request, listing_id):
        SavedListing.objects.filter(user=request.user, listing_id=listing_id).delete()
        return Response(status=204)


class ConversationView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        return Response(ConversationSerializer(conversations_for(request.user), many=True, context={'request': request}).data)

    def post(self, request):
        from rest_framework import serializers
        listing_id = serializers.IntegerField(min_value=1).run_validation(request.data.get('listing'))
        listing = get_object_or_404(Listing, pk=listing_id, is_active=True)
        if listing.owner_id == request.user.pk:
            return Response({'detail': 'Өөрийн зар руу мессеж бичих боломжгүй.'}, status=400)
        conversation, _ = Conversation.objects.get_or_create(listing=listing, buyer=request.user)
        return Response(ConversationSerializer(conversation, context={'request': request}).data, status=201)


class MessageView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, conversation_id):
        conversation = get_object_or_404(conversations_for(request.user), pk=conversation_id)
        return Response(MessageSerializer(conversation.messages.all(), many=True, context={'request': request}).data)

    def post(self, request, conversation_id):
        conversation = get_object_or_404(conversations_for(request.user), pk=conversation_id)
        serializer = MessageSerializer(data=request.data, context={'request': request})
        serializer.is_valid(raise_exception=True)
        serializer.save(conversation=conversation, sender=request.user)
        return Response(serializer.data, status=201)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def workspace(request):
    Profile.objects.get_or_create(user=request.user)
    context = {'request': request}
    return Response({
        'user': ProfileSerializer(request.user).data,
        'listings': ListingSerializer(visible_listings(request.user), many=True, context=context).data,
        'saved': list(SavedListing.objects.filter(user=request.user).values_list('listing_id', flat=True)),
        'conversations': ConversationSerializer(conversations_for(request.user), many=True, context=context).data,
    })
