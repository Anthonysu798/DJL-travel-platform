// Assert that a form rejects an empty (or invalid) submit with the product's own inline messages:
// role=alert text under the fields, focus on the first invalid control, the form opted out of
// native bubbles (noValidate) and no request left the page.
import assert from 'node:assert/strict';

export function missingMessages(found, expected) {
  const normal = text => text.replace(/\s+/g, ' ').replace(/[’‘]/g, "'").trim();
  const seen = found.map(normal);
  return expected.filter(message => !seen.some(text => text.includes(normal(message))));
}

export async function expectInlineValidation(page, form, { submit, messages }) {
  assert.equal(await form.evaluate(element => element.noValidate), true, 'Form must set noValidate so no browser bubble appears.');
  const posts = [];
  const record = request => {
    if (request.method() !== 'GET' && new URL(request.url()).pathname.startsWith('/backend/')) posts.push(new URL(request.url()).pathname);
  };
  page.on('request', record);
  try {
    await form.getByRole('button', { name: submit, exact: true }).click();
    await form.getByRole('alert').first().waitFor();
    // Messages animate in; give every expected message a moment to mount.
    await page.waitForFunction(({ selector, count }) => document.querySelectorAll(selector).length >= count,
      { selector: 'form [role=alert]', count: messages.length }, { timeout: 5_000 }).catch(() => {});
    const found = await form.getByRole('alert').allInnerTexts();
    const absent = missingMessages(found, messages);
    assert.deepEqual(absent, [], 'Missing inline validation messages: ' + absent.join(' | '));
    const focus = await page.evaluate(() => {
      const element = document.activeElement;
      return { invalid: element?.getAttribute('aria-invalid'), described: element?.getAttribute('aria-describedby') ?? '' };
    });
    assert.equal(focus.invalid, 'true', 'Focus must move to the first invalid control.');
    assert.match(focus.described, /-error$/, 'The focused control must reference its message.');
    assert.deepEqual(posts, [], 'Invalid submit must not send a request.');
    return found.length;
  } finally {
    page.off('request', record);
  }
}
