from django.contrib import admin
from .models import Profile, Listing, SavedListing, Conversation, Message, UploadedImage


@admin.register(Profile)
class ProfileAdmin(admin.ModelAdmin):
    list_display = ['user', 'phone', 'organization']
    search_fields = ['user__username', 'user__email']


@admin.register(Listing)
class ListingAdmin(admin.ModelAdmin):
    list_display = ['title', 'owner', 'category', 'price', 'is_active']
    list_filter = ['is_active', 'category']
    search_fields = ['title', 'owner__username']


admin.site.register(SavedListing)
admin.site.register(Conversation)
admin.site.register(Message)


@admin.register(UploadedImage)
class UploadedImageAdmin(admin.ModelAdmin):
    list_display = ['id', 'file', 'owner', 'width', 'height', 'created_at']
    readonly_fields = ['file', 'owner', 'width', 'height', 'created_at']
    search_fields = ['file', 'owner__username']

    def has_add_permission(self, request):
        return False
