from django.apps import AppConfig
from django.db.backends.signals import connection_created


def install_casefold(sender, connection, **kwargs):
    if connection.vendor == 'sqlite':
        connection.connection.create_function('HAANA_CASEFOLD', 1, lambda text: (text or '').casefold(), deterministic=True)


class MarketplaceConfig(AppConfig):
    default_auto_field = 'django.db.models.BigAutoField'
    name = 'marketplace'

    def ready(self):
        connection_created.connect(install_casefold, dispatch_uid='haana_sqlite_casefold', weak=False)
