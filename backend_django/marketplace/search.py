from django.db import connection
from django.db.models import CharField, F, Func, Q, Value
from django.db.models.functions import Cast, Coalesce, Concat


ALIASES = {
    'zasvar': ['засвар', 'repair'], 'repair': ['repair', 'засвар'],
    'computer': ['computer', 'компьютер', 'laptop'], 'компьютер': ['компьютер', 'computer', 'laptop'],
    'hool': ['хоол', 'ресторан', 'кафе'], 'үсчин': ['үсчин', 'салон'],
    'uscin': ['үсчин', 'салон'], 'auto': ['авто', 'машин'], 'авто': ['авто', 'машин'],
}


def text_filter(queryset, fields, query, alias='_directory_text'):
    """Case-fold both sides, including Cyrillic on SQLite; AND words, OR aliases."""
    words = query.casefold().split()[:8]
    if not words:
        return queryset
    parts = []
    for field in fields:
        parts.extend([Coalesce(Cast(F(field), CharField()), Value('')), Value(' ')])
    function = 'HAANA_CASEFOLD' if connection.vendor == 'sqlite' else 'LOWER'
    expression = Func(Concat(*parts, output_field=CharField()), function=function, output_field=CharField())
    queryset = queryset.alias(**{alias: expression})
    for word in words:
        condition = Q()
        for variant in ALIASES.get(word, [word]):
            condition |= Q(**{f'{alias}__contains': variant})
        queryset = queryset.filter(condition)
    return queryset
