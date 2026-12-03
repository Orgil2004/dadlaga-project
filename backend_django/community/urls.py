from django.urls import path
from . import views
from .images import ImageUploadView

urlpatterns = [
    path('sellers/<int:user_id>/', views.seller_store),
    path('images/', ImageUploadView.as_view()),
    path('auth/register/', views.register),
    path('auth/login/', views.login),
    path('auth/logout/', views.logout),
    path('auth/me/', views.me),
    path('workspace/', views.workspace),
    path('saved/', views.SavedView.as_view()),
    path('saved/<int:listing_id>/', views.SavedDetailView.as_view()),
    path('conversations/', views.ConversationView.as_view()),
    path('conversations/<int:conversation_id>/messages/', views.MessageView.as_view()),
]
