// Unit tests for keyboard-only navigation helpers (lib/keyboard.mjs).
import test from 'node:test';
import assert from 'node:assert/strict';
import { describeMatcher, hasVisibleFocus, matchesFocus, pressRepeated, tabTo } from './keyboard.mjs';

const facts = { tag: 'BUTTON', name: '', label: 'Monday, January 11, 2027', text: '11', day: '2027-01-11', role: '', visibleFocus: true };

test('focus matchers compare names exactly and text or labels by string or pattern', () => {
  assert.ok(matchesFocus(facts, { day: true }));
  assert.ok(matchesFocus(facts, { label: /January 11/ }));
  assert.ok(matchesFocus(facts, { text: '11', tag: 'BUTTON' }));
  assert.ok(matchesFocus(facts, { textOrLabel: /Monday/ }));
  assert.ok(!matchesFocus(facts, { text: '1' }));
  assert.ok(!matchesFocus(facts, { name: 'pickup' }));
  assert.ok(!matchesFocus({ ...facts, day: '' }, { day: true }));
  assert.ok(!matchesFocus(null, { day: true }));
  assert.equal(describeMatcher({ name: 'pickup', text: /Pay/ }), 'name=pickup,text=/Pay/');
});

test('tabTo presses Tab until the match and fails with the target named', async () => {
  const sequence = [{ name: 'a' }, { name: 'b' }, { name: 'pickup' }];
  const pressed = [];
  let index = -1;
  const page = { keyboard: { press: async key => { pressed.push(key); index++; } }, evaluate: async () => sequence[Math.min(index, sequence.length - 1)] };
  const stops = [];
  assert.deepEqual(await tabTo(page, { name: 'pickup' }, { stops }), { name: 'pickup', visibleFocus: false });
  assert.deepEqual(pressed, ['Tab', 'Tab', 'Tab']);
  assert.equal(stops.length, 3);
  index = -1;
  await tabTo(page, { name: 'b' }, { backwards: true });
  assert.equal(pressed.at(-1), 'Shift+Tab');
  index = -1;
  await assert.rejects(tabTo(page, { name: 'missing' }, { max: 4 }), /never reached name=missing within 4 Tab presses/);
});

test('a focus indicator is an outline or a shadow the control does not have at rest', () => {
  const none = { outline: false, shadow: 'none', restShadow: 'none' };
  const resting = 'rgba(0, 0, 0, 0.1) 0px 1px 2px 0px';
  assert.equal(hasVisibleFocus({ self: { ...none, outline: true } }), true);
  // Regression: a button with a resting shadow and no focus style must not pass.
  assert.equal(hasVisibleFocus({ self: { outline: false, shadow: resting, restShadow: resting } }), false);
  assert.equal(hasVisibleFocus({ self: { outline: false, shadow: resting + ', rgb(23, 23, 21) 0px 0px 0px 3px', restShadow: resting } }), true);
  // A calendar day ringed on its inner span, and a time select ringed by its segment four levels up.
  assert.equal(hasVisibleFocus({ self: none, children: [{ outline: false, shadow: 'rgb(0, 0, 0) 0px 0px 0px 2px' }] }), true);
  assert.equal(hasVisibleFocus({ self: none, ancestors: [{ outline: false }, { outline: false }, { outline: false }, { outline: true }] }), true);
  assert.equal(hasVisibleFocus({ self: none, children: [{ outline: false, shadow: 'none' }], ancestors: [{ outline: false }] }), false);
  assert.equal(hasVisibleFocus(undefined), false);
});

test('pressRepeated sends every key with no pacing by default, and pauses only when asked', async () => {
  const calls = [];
  const page = { keyboard: { press: async key => calls.push('press ' + key) }, waitForTimeout: async ms => calls.push('wait ' + ms) };
  await pressRepeated(page, 'ArrowRight', 3);
  assert.deepEqual(calls, ['press ArrowRight', 'press ArrowRight', 'press ArrowRight']);
  calls.length = 0;
  await pressRepeated(page, 'ArrowDown', 2, 50);
  assert.deepEqual(calls, ['press ArrowDown', 'wait 50', 'press ArrowDown', 'wait 50']);
  calls.length = 0;
  await pressRepeated(page, 'ArrowDown', 0);
  assert.deepEqual(calls, []);
});
