// Something on or off, on the right of its row
export default function Switch({ label, on, disabled = false, onChange }) {
  return (
    <button type="button" className="switch" role="switch" aria-checked={on} aria-label={label} disabled={disabled} onClick={() => onChange(!on)}>
      <span />
    </button>
  );
}
