import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { test } from 'node:test';

// Distinguish a refusal, an action still to take and an issued ticket.
// These checks cover financial meaning rather than translation fluency.
const languages = ['fr', 'es', 'zh-Hans', 'zh-Hant'];
const meaning = [
  ['Declined test payment', /refusé/i, /rechazado/i, /拒绝/, /拒絕/],
  ['Complete test verification', /^Terminer|^Confirmer/, /^Completar|^Finalizar/, /完成.*验证/, /完成.*驗證/],
  ['Retry same purchase', /réessayer/i, /reintentar|volver a intentar/i, /重试.*订单|重试.*预订/, /重試.*訂單|重試.*預訂/],
  ['Request fresh quote', /nouveau (prix|devis|tarif)/i, /nuevo precio|nueva cotización/i, /报价|价格/, /報價|價格/],
  ['Ticket issued', /billet émis/i, /billete emitido|boleto emitido/i, /已出票|机票已签发/, /已出票|機票已簽發/],
  ['Your session ended. Sign in again.', /connectez-vous/i, /inicia sesión|inicie sesión/i, /重新登录/, /重新登入/],
  ['Fee', /frais/i, /cargo|comisión/i, /手续费/, /手續費/],
  ['Keep booking', /conserver/i, /mantener|conservar/i, /保留预订/, /保留預訂/],
  ['Booking reference', /référence de réservation/i, /referencia.*reserva/i, /预订编号/, /預訂編號/],
  ['Airline booking reference', /compagnie aérienne/i, /aerolínea/i, /航空公司.*编号/, /航空公司.*代號/],
  ['Refund to original payment', /moyen de paiement d’origine/i, /método de pago original/i, /原路退/, /原路退/],
  ['Late cancellation, within 24 hours of pick-up', /24 h avant/i, /24 horas previas/i, /取车前 24 小时/, /取車前 24 小時/],
];
for (const [n, locale] of languages.entries()) {
  const messages = JSON.parse(readFileSync(new URL('../../packages/i18n/messages/'+locale+'.json',import.meta.url)));
  for (const [key,...rules] of meaning) {
    test(locale+' preserves the booking action or result for '+key, () => {
      assert.match(messages[key],rules[n]);
    });
  }
  test(locale+' keeps exactly one price in the pay and consent controls', () => {
    for (const key of ['Pay {0}', 'I accept the total of {0} and the booking terms.']) {
      assert.deepEqual(messages[key].match(/\{\d+\}/g),['{0}']);
    }
  });
}
