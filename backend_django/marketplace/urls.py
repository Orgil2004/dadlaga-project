from django.urls import path
from . import views
from . import promotion_views

urlpatterns = [
    path('business/promotions/', promotion_views.PromotionView.as_view()),
    path('business/promotions/<int:promotion_id>/invoice/', promotion_views.PromotionInvoiceView.as_view()),
    path('business/promotions/<int:promotion_id>/payment/', promotion_views.PromotionPaymentView.as_view()),
    path('business/promotions/<int:promotion_id>/cancel/', promotion_views.PromotionCancelView.as_view()),
    path('payments/qpay/promotions/<uuid:callback_token>/', promotion_views.promotion_callback),
    path('search/', views.search),
    path('business/', views.BusinessView.as_view()),
    path('orders/', views.OrderView.as_view()),
    path('orders/<int:order_id>/status/', views.OrderStatusView.as_view()),
    path('orders/<int:order_id>/invoice/', views.InvoiceView.as_view()),
    path('orders/<int:order_id>/payment/', views.CheckPaymentView.as_view()),
    path('reviews/', views.ReviewView.as_view()),
    path('organizations/<int:organization_id>/reviews/', views.business_reviews),
    path('payments/qpay/callback/<uuid:callback_token>/', views.qpay_callback),
]
