// The window measures and points in its own pixels; what is placed is written in the pixels of the app, which grow and
// shrink with its zoom (Ctrl+= and Ctrl+-). Everything measured to place something goes through here
export function zoomNow() {
  return parseFloat(document.documentElement.style.zoom) || 1;
}

// The box of an element, in the pixels of the app
export function boxOf(element) {
  const box = element.getBoundingClientRect();
  const zoom = zoomNow();
  return Object.fromEntries(["left", "top", "right", "bottom", "width", "height"].map((side) => [side, box[side] / zoom]));
}

// Where the pointer is, and how large the window is
export function pointOf(event) {
  const zoom = zoomNow();
  return { x: event.clientX / zoom, y: event.clientY / zoom };
}
export function windowSize() {
  const zoom = zoomNow();
  return { width: window.innerWidth / zoom, height: window.innerHeight / zoom };
}
