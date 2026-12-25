// Makes one finger scroll, as on any touch device, and two fingers drag the mouse.
// KasmVNC does the opposite. It announces gestures as events on its canvas; this
// sees them first and swaps the two.
const COAST_MS = 325; // how quickly a flick slows down
let startX, startY, last, speedX, speedY, coasting, stopped;

const swap = (event) => {
  const gesture = event.detail;
  // Safari has its own events with these names, without a gesture type
  if (!gesture?.type || gesture.coasting) return;
  if (gesture.type === 'onetap' && stopped) {
    event.stopPropagation(); // this tap only stopped a flick, so don't click
  } else if (gesture.type === 'twodrag') {
    gesture.type = 'drag';
    gesture.clientX += gesture.magnitudeX;
    gesture.clientY += gesture.magnitudeY;
  } else if (gesture.type === 'drag') {
    const { clientX: x, clientY: y } = gesture;
    const now = performance.now();
    if (event.type === 'gesturestart') {
      [startX, startY, speedX, speedY] = [x, y, 0, 0];
      last = { x, y, now };
    } else if (event.type === 'gesturemove' && now > last.now) {
      const weight = Math.min(1, (now - last.now) / 50);
      speedX += weight * ((x - last.x) / (now - last.now) - speedX);
      speedY += weight * ((y - last.y) / (now - last.now) - speedY);
      last = { x, y, now };
    } else if (event.type === 'gestureend' && now - last.now < 60 && Math.hypot(speedX, speedY) > 0.3) {
      coast(event.target, now);
    }
    Object.assign(gesture, {
      type: 'twodrag', clientX: startX, clientY: startY, magnitudeX: x - startX, magnitudeY: y - startY,
    });
  }
};

const coast = (canvas, began) => {
  const step = (now) => {
    const gone = Math.max(0, now - began);
    const distance = COAST_MS * (1 - Math.exp(-gone / COAST_MS));
    canvas.dispatchEvent(new CustomEvent('gesturemove', { detail: {
      type: 'twodrag', coasting: true, clientX: startX, clientY: startY,
      magnitudeX: last.x - startX + speedX * distance, magnitudeY: last.y - startY + speedY * distance,
    } }));
    coasting = gone < 5 * COAST_MS && requestAnimationFrame(step);
  };
  coasting = requestAnimationFrame(step);
};

for (const type of ['gesturestart', 'gesturemove', 'gestureend']) document.addEventListener(type, swap, true);
document.addEventListener('touchstart', () => {
  stopped = Boolean(coasting);
  cancelAnimationFrame(coasting);
  coasting = false;
}, { capture: true, passive: true });

// KasmVNC opens the keyboard as the finger lifts, and phones may refuse to show it
// then. A click is always allowed. The hidden button is Kasm's own keyboard toggle.
let pressed;
document.addEventListener('pointerdown', () => { pressed = performance.now(); }, { capture: true, passive: true });
document.addEventListener('click', ({ target }) => {
  // Holding it for 350 ms opens the extra keys instead
  if (target.id === 'noVNC_keyboard_control_handle' && performance.now() - pressed < 350) {
    document.getElementById('noVNC_keyboard_button').click();
  }
});
