
import os
import json
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent

# =====================================
# SECURITY SETTINGS
# =====================================

SECRET_KEY = os.environ.get(
    'SECRET_KEY',
    'django-insecure-local-development-only'
)

DEBUG = os.environ.get(
    'DEBUG',
    'True'
).lower() == 'true'

ALLOWED_HOSTS = [
    'localhost',
    '127.0.0.1',
    '[::1]',
]

# Render hostname
RENDER_EXTERNAL_HOSTNAME = os.environ.get(
    'RENDER_EXTERNAL_HOSTNAME'
)

if RENDER_EXTERNAL_HOSTNAME:
    ALLOWED_HOSTS.append(RENDER_EXTERNAL_HOSTNAME)

# =====================================
# INSTALLED APPS
# =====================================

INSTALLED_APPS = [
    'django.contrib.admin',
    'django.contrib.auth',
    'django.contrib.contenttypes',
    'django.contrib.sessions',
    'django.contrib.messages',
    'django.contrib.staticfiles',

    # Django REST Framework
    'rest_framework',
    'rest_framework.authtoken',

    # CORS
    'corsheaders',

    # Organization API
    'organizations',
    'community',
    'marketplace',
]

# =====================================
# MIDDLEWARE
# =====================================

MIDDLEWARE = [
    'django.middleware.security.SecurityMiddleware',

    # Flutter Web CORS
    'corsheaders.middleware.CorsMiddleware',

    'django.contrib.sessions.middleware.SessionMiddleware',
    'django.middleware.common.CommonMiddleware',
    'django.middleware.csrf.CsrfViewMiddleware',
    'django.contrib.auth.middleware.AuthenticationMiddleware',
    'django.contrib.messages.middleware.MessageMiddleware',
    'django.middleware.clickjacking.XFrameOptionsMiddleware',
]

# =====================================
# URL CONFIGURATION
# =====================================

ROOT_URLCONF = 'config.urls'

# =====================================
# TEMPLATES
# =====================================

TEMPLATES = [
    {
        'BACKEND': 'django.template.backends.django.DjangoTemplates',
        'DIRS': [],
        'APP_DIRS': True,
        'OPTIONS': {
            'context_processors': [
                'django.template.context_processors.debug',
                'django.template.context_processors.request',
                'django.contrib.auth.context_processors.auth',
                'django.contrib.messages.context_processors.messages',
            ],
        },
    },
]

WSGI_APPLICATION = 'config.wsgi.application'

# =====================================
# DATABASE
# =====================================

# Local SQLite database
DATABASES = {
    'default': {
        'ENGINE': 'django.db.backends.sqlite3',
        'NAME': os.environ.get('DATABASE_PATH', BASE_DIR / 'db.sqlite3'),
    }
}

# =====================================
# PASSWORD VALIDATION
# =====================================

AUTH_PASSWORD_VALIDATORS = [
    {
        'NAME':
        'django.contrib.auth.password_validation.UserAttributeSimilarityValidator',
    },
    {
        'NAME':
        'django.contrib.auth.password_validation.MinimumLengthValidator',
    },
    {
        'NAME':
        'django.contrib.auth.password_validation.CommonPasswordValidator',
    },
    {
        'NAME':
        'django.contrib.auth.password_validation.NumericPasswordValidator',
    },
]

# =====================================
# LANGUAGE AND TIME
# =====================================

LANGUAGE_CODE = 'en-us'

TIME_ZONE = 'Asia/Ulaanbaatar'

USE_I18N = True

USE_TZ = True

# =====================================
# STATIC FILES
# =====================================

STATIC_URL = '/static/'
MEDIA_URL = '/media/'
MEDIA_ROOT = Path(os.environ.get('MEDIA_ROOT', BASE_DIR / 'media'))

STATIC_ROOT = BASE_DIR / 'staticfiles'

# =====================================
# DJANGO REST FRAMEWORK
# =====================================

REST_FRAMEWORK = {
    'DEFAULT_AUTHENTICATION_CLASSES': [
        'rest_framework.authentication.TokenAuthentication',
        'rest_framework.authentication.SessionAuthentication',
    ],
    'DEFAULT_PERMISSION_CLASSES': [
        'rest_framework.permissions.AllowAny',
    ],
    'DEFAULT_RENDERER_CLASSES': [
        'rest_framework.renderers.JSONRenderer',
        'rest_framework.renderers.BrowsableAPIRenderer',
    ],
}

# =====================================
# FLUTTER WEB CORS SETTINGS
# =====================================

# Local Flutter Web development
CORS_ALLOWED_ORIGIN_REGEXES = [
    r'^http://localhost:\d+$',
    r'^http://127\.0\.0\.1:\d+$',
]

# Production Flutter Web origin
FRONTEND_URL = os.environ.get('FRONTEND_URL')

if FRONTEND_URL:
    CORS_ALLOWED_ORIGINS = [
        FRONTEND_URL.rstrip('/')
    ]

# Allow standard HTTP methods
CORS_ALLOW_METHODS = [
    'DELETE',
    'GET',
    'OPTIONS',
    'PATCH',
    'POST',
    'PUT',
]

CORS_ALLOW_HEADERS = [
    'accept',
    'authorization',
    'content-type',
    'origin',
    'user-agent',
    'x-csrftoken',
    'x-requested-with',
]

CORS_ALLOW_CREDENTIALS = False

# =====================================
# EMAIL SETTINGS
# =====================================

EMAIL_BACKEND = (
    'django.core.mail.backends.console.EmailBackend'
)

DEFAULT_FROM_EMAIL = 'noreply@haanave.local'

# Server-only, per-organization credentials. Never included in API responses.
QPAY_CONFIG_FILE = Path(os.environ.get('QPAY_CONFIG_FILE', BASE_DIR.parent / '.local' / 'qpay.json'))
_qpay_local = json.loads(QPAY_CONFIG_FILE.read_text(encoding='utf-8-sig')) if QPAY_CONFIG_FILE.is_file() else {}
QPAY_MERCHANTS = json.loads(os.environ['QPAY_MERCHANTS_JSON']) if os.environ.get('QPAY_MERCHANTS_JSON') else _qpay_local.get('merchants', {})
QPAY_API_BASE_URL = os.environ.get('QPAY_API_BASE_URL', _qpay_local.get('base_url', 'https://merchant-sandbox.qpay.mn'))
QPAY_CALLBACK_BASE_URL = os.environ.get('QPAY_CALLBACK_BASE_URL', _qpay_local.get('callback_base_url', ''))
QPAY_PLATFORM_MERCHANT = json.loads(os.environ['QPAY_PLATFORM_MERCHANT_JSON']) if os.environ.get('QPAY_PLATFORM_MERCHANT_JSON') else _qpay_local.get('platform_merchant', {})
