
from django.contrib import admin
from django.urls import path, include
from community.images import public_image_file

from rest_framework.routers import DefaultRouter

from organizations.views import (
    CategoryViewSet,
    OrganizationViewSet,
    ProductViewSet,
)
from community.views import ListingViewSet
from marketplace.views import OfferViewSet

router = DefaultRouter()
router.register(r'listings', ListingViewSet, basename='listing')
router.register(r'business/offers', OfferViewSet, basename='business-offer')

router.register(
    r'organizations',
    OrganizationViewSet,
    basename='organization'
)

router.register(
    r'categories',
    CategoryViewSet,
    basename='category'
)

router.register(
    r'products',
    ProductViewSet,
    basename='product'
)

urlpatterns = [
    path('media/<path:filename>', public_image_file, name='marketplace-photo'),
    path('admin/', admin.site.urls),
    path('api/', include('marketplace.urls')),
    path('api/', include('community.urls')),

    path('api/', include(router.urls)),

    path(
        'api-auth/',
        include('rest_framework.urls')
    ),

    path('', include(router.urls)),
]
