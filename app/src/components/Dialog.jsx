import { useEffect, useRef } from "react";
import { X } from "lucide-react";
import { t } from "../i18n.js";

// A small window over the app: it takes the focus and keeps it, closes with Escape or a click outside, and gives the
// focus back
export default function Dialog({ title, onClose, className = "", children }) {
  const box = useRef(null);
  const closing = useRef(onClose);
  closing.current = onClose;

  useEffect(() => {
    const before = document.activeElement;
    box.current?.focus();
    const close = (event) => {
      if (event.key === "Escape" && !event.defaultPrevented) closing.current();
      if (event.key !== "Tab" || !box.current) return;
      // (Tab goes round inside the window, never to the app behind it)
      const stops = [...box.current.querySelectorAll("button, input, select, textarea, a[href], [tabindex]")].filter((item) => item.tabIndex >= 0 && !item.disabled && item.offsetParent);
      const [first, last] = [stops[0], stops.at(-1)];
      const here = document.activeElement;
      if (!box.current.contains(here) || (event.shiftKey ? here === first || here === box.current : here === last)) {
        event.preventDefault();
        (event.shiftKey ? last : first)?.focus();
      }
    };
    document.addEventListener("keydown", close);
    return () => {
      document.removeEventListener("keydown", close);
      before?.focus?.();
    };
  }, []);

  return (
    <div className="dialog-backdrop" onMouseDown={onClose}>
      <div className={`dialog ${className}`} role="dialog" aria-modal="true" aria-label={title} tabIndex={-1} ref={box} onMouseDown={(event) => event.stopPropagation()}>
        <header>
          <h2>{title}</h2>
          <button className="icon-button dialog-close" onClick={onClose} aria-label={t("Close")}>
            <X size={18} />
          </button>
        </header>
        {children}
      </div>
    </div>
  );
}
