import { useEffect, useRef } from "react";
import { ArrowUp, FileText, Folder, Square, X } from "lucide-react";
import PlusMenu from "./PlusMenu.jsx";
import { PiArrowElbowDownLeftBold } from "react-icons/pi";
import { keys } from "../platform.js";
import { t } from "../i18n.js";
import { openUrl, REPOSITORY } from "../lambek.js";

export default function Composer({ text, onText, busy, onStop, attachments, onAttach, onDetach, onSend, onSendNow, waiting = 0, onInsert, onTools, focus, onClearFocus, placeholder, focusToken, compact = false }) {
  const field = useRef(null);

  // The field grows with its text, and takes the focus when a text is set from outside
  useEffect(() => {
    const element = field.current;
    if (!element) return;
    element.style.height = "auto";
    element.style.height = `${Math.min(element.scrollHeight, 233)}px`;
  }, [text]);

  // (the cursor at the end, after a text set from outside: "list the .log files in " waits for its folder)
  useEffect(() => {
    const element = field.current;
    if (!element) return;
    element.focus();
    element.setSelectionRange(element.value.length, element.value.length);
  }, [focus, focusToken]);

  // (while Lambek works, what is sent waits its turn)
  const canSend = Boolean(text.trim() || attachments.length > 0);

  function send() {
    if (canSend) onSend(text);
  }

  // Send: an arrow while empty; once there is something to send, the return that sends it. While Lambek works, Stop,
  // until something is written: then it is sent after the current answer
  const action = busy && !canSend ? (
    <button className="stop" onClick={onStop} data-tip={t("Stop")} data-keys={keys("Esc")} aria-label={t("Stop")}>
      {/* (a full square alone: no outline, no button around it) */}
      <Square size={14} fill="currentColor" strokeWidth={0} />
    </button>
  ) : (
    <button className={`send ${compact ? "quiet" : ""}`} onClick={send} disabled={!canSend} data-tip={busy ? t("Send after this answer") : t("Send message")} data-keys={keys("Enter")} aria-label={busy ? t("Send after this answer") : t("Send message")}>
      {compact ? <PiArrowElbowDownLeftBold size={15} /> : <ArrowUp size={16} />}
    </button>
  );

  const field_ = (
    <textarea
      ref={field}
      value={text}
      rows={1}
      placeholder={placeholder}
      aria-label={t("Request")}
      onChange={(event) => onText(event.target.value)}
      onKeyDown={(event) => {
        // (a message about one step says so in the field itself; Esc lets the step go, when Lambek is not working)
        if (event.key === "Escape" && focus && !busy) {
          event.preventDefault();
          event.stopPropagation();
          onClearFocus?.();
          return;
        }
        if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) {
          event.preventDefault();
          // (Ctrl+Enter while Lambek works: what waits, and what is written, at once, before what it is doing)
          if (busy && (event.ctrlKey || event.metaKey) && (canSend || waiting > 0)) onSendNow?.(text);
          else send();
        }
      }}
      autoFocus
    />
  );

  const box = (
    <div className={`composer ${compact ? "compact" : ""}`}>
      {attachments.length > 0 && (
        <div className="files">
          {attachments.map((file) => (
            <div key={file.path} className={`file ${file.isImage ? "image" : ""}`} title={file.path}>
              {file.isImage && file.preview ? (
                <img src={file.preview} alt={file.name} />
              ) : (
                <>
                  {file.isFolder ? <Folder size={15} /> : <FileText size={15} />}
                  <span className="file-name">{file.name}</span>
                  <span className="file-type">{file.isFolder ? "folder" : file.extension}</span>
                </>
              )}
              <button className="file-remove" onClick={() => onDetach(file.path)} title={t("Remove")} aria-label={t("Remove {0}", file.name)}>
                <X size={11} strokeWidth={2} />
              </button>
            </div>
          ))}
        </div>
      )}

      {compact ? (
        <div className="composer-row">
          {field_}
          {action}
        </div>
      ) : (
        field_
      )}

      {!compact && (
        <div className="composer-bar">
          <PlusMenu onAttach={onAttach} onInsert={onInsert} onTools={onTools} />
          <span className="spacer" />
          {action}
        </div>
      )}
    </div>
  );

  if (!compact) return box;

  // In a chat: a slim composer, and below it the + and one small line
  return (
    <div className="composer-wrap">
      {box}
      <div className="composer-foot">
        <PlusMenu onAttach={onAttach} onInsert={onInsert} onTools={onTools} />
        <Disclaimer />
      </div>
    </div>
  );
}

// One small line under the composer: where Lambek can be wrong (it can read a sentence wrong; what it proves from
// its reading holds), where to check it, and a link to how it works
export function Disclaimer() {
  const page = `https://github.com/${REPOSITORY}`;
  return (
    <p className="disclaimer">
      <a
        href={page}
        onClick={(event) => {
          event.preventDefault();
          openUrl(page);
        }}
      >
        {t("Lambek can misread. Check its reading.")}
      </a>
    </p>
  );
}
