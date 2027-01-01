import { useEffect, useRef } from "react";
import { ArrowLeft } from "lucide-react";
import { t } from "../i18n.js";

// A page opened from a page of the settings, in its place: the way back stays at the top, whatever is scrolled
export default function SubPage({ title, onBack, children }) {
  const back = useRef(null);
  useEffect(() => back.current?.focus(), []);

  return (
    <>
      <div className="page-back">
        <button ref={back} onClick={onBack}>
          <ArrowLeft size={16} aria-hidden="true" />
          {t("Back")}
        </button>
      </div>
      <h3>{title}</h3>
      {children}
    </>
  );
}
