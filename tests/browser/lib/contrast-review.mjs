// Supplemental triage for axe's incomplete color-contrast results. Work in
// memory, with all text removed before capture. Return only measurements
// and generic element types. Never persist DOM text, selectors or pixels.
const blank = `
  *, *::before, *::after, input::placeholder, textarea::placeholder {
    -webkit-text-fill-color: transparent !important;
    -webkit-text-stroke-color: transparent !important;
    text-shadow: none !important;
    text-decoration-color: transparent !important;
    caret-color: transparent !important;
  }
  .ops-lookup svg { visibility:hidden !important; }`;

async function geometry({ selectors, target }) {
  const match = selector => {
    try { return document.querySelector(selector); } catch { return null; }
  };
  if (target !== null) {
    match(selectors[target])?.scrollIntoView({ block:'center', inline:'center', behavior:'instant' });
    await new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)));
  }
  const inView = rect => rect.top < innerHeight && rect.bottom > 0 && rect.left < innerWidth && rect.right > 0;
  await Promise.all([...document.images].filter(img => inView(img.getBoundingClientRect()))
    .map(img => img.decode().catch(() => {})));
  await document.fonts.ready;
  const ctx = document.createElement('canvas').getContext('2d', { willReadFrequently:true });
  return selectors.map((selector, index) => {
    const source = match(selector);
    let el = source, ink = 'text';
    const tag = source?.tagName ?? 'unknown';
    if (source?.matches('.date-control input[type=date]')) {
      // The native mask is hidden until typing. Its visible sibling
      // paints a formatted date or the translated Add date prompt.
      const label = [...source.parentElement.querySelectorAll('.date-hint, .date-display')]
        .find(item => item.checkVisibility({ checkOpacity:true, checkVisibilityCSS:true }));
      if (label) { el = label; ink = 'date label'; }
    }
    if (source?.matches('.ops-lookup[aria-label]') && parseFloat(getComputedStyle(source).fontSize) === 0) {
      el = source.querySelector('svg');
      ink = 'named icon';
    }
    if (!el || !el.checkVisibility({ checkOpacity:true, checkVisibilityCSS:true })) {
      return { index, tag, reason:el ? 'hidden' : 'not found' };
    }
    const region = el.closest('header,nav,footer,aside,main,form,section')?.tagName ?? 'other';
    const placeholder = el.matches('input:placeholder-shown,textarea:placeholder-shown');
    const style = getComputedStyle(el, placeholder ? '::placeholder' : null);
    let opacity = placeholder ? Number(style.opacity) : 1;
    for (let parent = el; parent; parent = parent.parentElement) opacity *= Number(getComputedStyle(parent).opacity);
    const size = parseFloat(style.fontSize), weight = parseInt(style.fontWeight);
    const threshold = ink === 'named icon' || size >= 24 || (weight >= 700 && size >= 56/3) ? 3 : 4.5;
    ctx.clearRect(0,0,1,1);
    if (parseFloat(style.webkitTextStrokeWidth)>0) ink = 'text stroke';
    ctx.fillStyle = ink === 'text stroke' ? style.webkitTextStrokeColor
      : ink === 'named icon' ? style.color : style.webkitTextFillColor || style.color;
    ctx.fillRect(0,0,1,1);
    const color = [...ctx.getImageData(0,0,1,1).data];
    color[3] = Math.round(opacity * color[3]);
    const lines = [];
    if (ink === 'named icon') lines.push(el.getBoundingClientRect());
    for (const node of el.childNodes) {
      if (node.nodeType !== Node.TEXT_NODE || !node.textContent.trim()) continue;
      const range = document.createRange();
      range.selectNodeContents(node);
      lines.push(...range.getClientRects());
    }
    if (placeholder) {
      const outer = el.getBoundingClientRect(), box = getComputedStyle(el);
      const start = outer.left + parseFloat(box.paddingLeft) + parseFloat(box.borderLeftWidth);
      ctx.font = style.font;
      const width = Math.min(outer.right - start - parseFloat(box.paddingRight),
        ctx.measureText(el.getAttribute('placeholder')).width);
      lines.push(new DOMRect(start, outer.top+(outer.height-size)/2, width, size));
    }
    if (!lines.length) return { index, tag, region, reason:'no direct text' };
    const rects = lines.filter(r => r.height > 0 && r.width > 0 && inView(r)).map(r =>
      [Math.max(0,Math.ceil(r.left)), Math.max(0,Math.ceil(r.top)),
        Math.min(innerWidth,Math.floor(r.right)), Math.min(innerHeight,Math.floor(r.bottom))]);
    // Center off-screen rail items and avoid measuring the fixed price bar
    // instead of the actual background on a narrow detail page.
    const bar = document.querySelector('.detail-price-bar:not([inert])');
    const barBox = bar?.getBoundingClientRect();
    const limit = barBox?.height && bar.checkVisibility({checkOpacity:true, checkVisibilityCSS:true}) && !bar.contains(el)
      ? Math.min(innerHeight,barBox.top) : innerHeight;
    const rail = el.closest('.discovery-strip')?.getBoundingClientRect();
    const full = rects.length && lines.every(r =>
      r.left >= Math.max(0,rail?.left ?? 0)-1 && r.right <= Math.min(innerWidth,rail?.right ?? innerWidth)+1 &&
      r.bottom <= limit+1 && r.top >= (el.closest('header,nav') ? -1 : 76));
    return { index, tag, region, ink, placeholder, size, weight, threshold, color, rects, full:Boolean(full) };
  });
}

async function sample({ image, probes }) {
  const bitmap = await createImageBitmap(new Blob([Uint8Array.from(atob(image), c => c.charCodeAt(0))]));
  const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
  const ctx = canvas.getContext('2d');
  ctx.drawImage(bitmap,0,0);
  bitmap.close();
  const pixels = ctx.getImageData(0,0,canvas.width,canvas.height).data;
  const linear = Array.from({length:256},(_,c) => c <= 10 ? c/3294.6 : ((c/255+.055)/1.055)**2.4);
  const luminance = (r,g,b) => .2126*linear[r] + .7152*linear[g] + .0722*linear[b];
  return probes.map(({rects, color, threshold, ...meta}) => {
    const alpha = color[3]/255;
    let minimum = Infinity, low = 0, points = 0;
    for (const [l,t,r,b] of rects) {
      for (let y=t; y<b; y++) for (let x=l; x<r; x++) {
        const i = (y*canvas.width+x)*4;
        const channel = n => Math.round(alpha*color[n]+(1-alpha)*pixels[i+n]);
        const bg = luminance(pixels[i],pixels[i+1],pixels[i+2]);
        const fg = luminance(channel(0),channel(1),channel(2));
        const ratio = (Math.max(bg,fg)+.05)/(Math.min(bg,fg)+.05);
        if (ratio < threshold) low++;
        minimum = Math.min(minimum,ratio);
        points++;
      }
    }
    return { ...meta, threshold, color, minimum:points ? +minimum.toFixed(3) : null, low, points };
  });
}

export async function reviewContrast(page, incomplete) {
  const nodes = incomplete.filter(test => test.id === 'color-contrast').flatMap(test => test.nodes);
  const selectors = nodes.map(node => node.target.length === 1 && typeof node.target[0] === 'string' ? node.target[0] : '');
  const pending = new Set(selectors.keys()), rows = [];
  let target = null;
  while (pending.size) {
    const list = await page.evaluate(geometry, { selectors, target });
    const probes = [];
    for (const index of pending) {
      const item = list[index];
      if (item.full || index === target) {
        pending.delete(index);
        if (item.rects?.length) probes.push(item);
        else rows.push({ index, tag:item.tag, region:item.region, reason:item.reason || 'outside viewport' });
      }
    }
    if (probes.length) {
      const image = (await page.screenshot({ animations:'disabled', caret:'hide', scale:'css', style:blank })).toString('base64');
      rows.push(...await page.evaluate(sample, { image, probes }));
    }
    target = pending.values().next().value;
  }
  return rows.sort((a,b) => a.index-b.index);
}
