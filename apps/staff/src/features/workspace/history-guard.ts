// This fixed script runs in the document head before the server-rendered staff
// markup can paint. A history restoration always goes back through the server,
// including Chromium traversals that report pageshow.persisted === false.
export const historyGuard = `(() => {
  let reloading = false;
  const lock = () => {
    document.documentElement.style.setProperty('visibility', 'hidden', 'important');
    const surface = document.querySelector('[data-staff-protected]');
    if (surface) {
      surface.setAttribute('inert', '');
      surface.replaceChildren();
    }
  };
  const revalidate = () => {
    lock();
    if (!reloading) {
      reloading = true;
      window.location.reload();
    }
  };
  const historyNavigation = performance.getEntriesByType('navigation')[0]?.type === 'back_forward';
  if (historyNavigation) lock();
  window.addEventListener('pagehide', lock, {capture: true});
  window.addEventListener('pageshow', event => {
    if (event.persisted || historyNavigation) revalidate();
  }, {capture: true});
  window.addEventListener('popstate', revalidate, {capture: true});
})();`;
