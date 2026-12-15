import 'package:flutter/material.dart';

/// The example host owns its locale and its own labels. Travel reads the
/// resolved locale through its view, without changing Shop preferences.
final shopCopy = {
  const Locale('en'): (
    back: 'Return to Shop',
    title: 'Sample host · Internal test',
    note: 'Synthetic Travel accounts and bookings. No real charges.',
    basket: 'Basket',
    open: 'Open',
    resume: 'Continue to',
  ),
  const Locale('fr'): (
    back: 'Retour à Shop',
    title: 'Application de démo · Test interne',
    note: 'Comptes et réservations fictifs. Aucun débit réel.',
    basket: 'Panier',
    open: 'Ouvrir',
    resume: 'Reprendre',
  ),
  const Locale('es'): (
    back: 'Volver a Shop',
    title: 'Aplicación de ejemplo · Prueba interna',
    note: 'Cuentas y reservas ficticias. No hay cargos reales.',
    basket: 'Cesta',
    open: 'Abrir',
    resume: 'Continuar en',
  ),
  const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'): (
    back: '返回 Shop',
    title: '示例应用 · 内部测试',
    note: '账号和预订均为模拟数据，不会实际扣款。',
    basket: '购物车',
    open: '打开',
    resume: '继续前往',
  ),
  const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'): (
    back: '返回 Shop',
    title: '範例應用程式 · 內部測試',
    note: '帳號與預訂均為模擬資料，不會實際扣款。',
    basket: '購物車',
    open: '開啟',
    resume: '繼續前往',
  ),
};

Locale resolveShopLocale(List<Locale>? devices, Iterable<Locale> supported) {
  for (final locale in devices ?? const <Locale>[]) {
    if (locale.languageCode == 'zh') {
      final traditional =
          locale.scriptCode == 'Hant' ||
          (locale.scriptCode == null &&
              const {'HK', 'TW', 'MO'}.contains(locale.countryCode));
      return Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: traditional ? 'Hant' : 'Hans',
      );
    }
    final language = Locale(locale.languageCode);
    if (supported.contains(language)) return language;
  }
  return supported.first;
}
