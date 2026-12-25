// A tick box that keeps the screen on while it's on the page. All recipes share it
const label = document.createElement('label');
label.innerHTML = '<input type="checkbox">Behåll skärmen på';
const box = label.firstChild;

let lock = Promise.resolve();
const update = () => {
  lock = lock.then((held) => {
    if (!box.checked || !label.isConnected) return held && held.release();
    return held && !held.released ? held : navigator.wakeLock.request('screen').catch(() => null);
  });
};

if (navigator.wakeLock) {
  box.checked = localStorage.getItem('keep awake') === 'true';
  box.addEventListener('change', () => localStorage.setItem('keep awake', box.checked));
  // The browser lets go when the page is hidden, and may want a touch before it holds on again
  ['change', 'visibilitychange', 'pointerup'].forEach((event) => document.addEventListener(event, update));

  customElements.define('keep-awake', class extends HTMLElement {
    connectedCallback() {
      this.append(label);
      update();
    }

    disconnectedCallback() {
      this.removeChild(label);
      update();
    }
  });
}
