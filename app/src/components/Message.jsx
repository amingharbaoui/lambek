import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { ChevronDown, ChevronRight, FileText, Folder, Info, Play, SmilePlus, X } from "lucide-react";
import EmojiPicker from "./EmojiPicker.jsx";
import { TbEdit } from "react-icons/tb";
import { PiArrowElbowDownLeftBold } from "react-icons/pi";
import { CheckArc, CopySlot } from "./Icons.jsx";
import { Working } from "./Status.jsx";
import Reading, { needsProof } from "./Reading.jsx";
import PlanActions from "./PlanActions.jsx";
import PlanGraph from "./PlanGraph.jsx";
import ServerRows from "./ServerRows.jsx";
import { language, t, typeset } from "../i18n.js";
import { openUrl } from "../lambek.js";
import { keys } from "../platform.js";
import { formatTime } from "../clock.js";

const REPLY = /(replied:|a répondu :)$/;

// A line is marked by its shape alone, the same in every language, as an editor marks code: the short word before a
// colon that opens an answer ("Oui :") is its verdict; a line that ends on a colon leads what follows; the numbers;
// what is quoted
const TOKENS = /(«[^»]*»|"[^"]*"|“[^”]*”|„[^“”]*[“”]|\b\d+(?:[.,]\d+)?\b)/;
function tokens(text) {
  return text.split(TOKENS).map((part, index) => {
    if (index % 2 === 0) return part;
    return <span key={index} className={/^\d/.test(part) ? "tk-number" : "tk-quote"}>{part}</span>;
  });
}

function highlight(text) {
  if (/\S\s?:\s*$/.test(text) && text.length > 2) return <span className="tk-lead">{text}</span>;
  const label = text.match(/^([^:.!?\d"«“„]{1,24}?)(\s?:)(\s.*)$/);
  if (label) {
    return (
      <>
        <b className="tk-verdict">{label[1]}</b>
        {label[2]}
        {tokens(label[3])}
      </>
    );
  }
  return tokens(text);
}

// Plain text from the engine: numbered steps, bullets, and server replies
function AnswerText({ text, said, after = null }) {
  const lines = text.split("\n");
  const blocks = [];

  for (let index = 0; index < lines.length; index++) {
    const line = lines[index];
    const last = blocks.at(-1);

    if (REPLY.test(line)) {
      blocks.push({ kind: "p", lines: [line] });
      blocks.push({ kind: "reply", lines: lines.slice(index + 1) });
      break;
    }
    if (/^\d+\.\s/.test(line)) {
      if (last?.kind === "ol") last.lines.push(line.replace(/^\d+\.\s/, ""));
      else blocks.push({ kind: "ol", lines: [line.replace(/^\d+\.\s/, "")] });
    } else if (/^-\s/.test(line)) {
      if (last?.kind === "ul") last.lines.push(line.slice(2));
      else blocks.push({ kind: "ul", lines: [line.slice(2)] });
    } else if (line.trim()) {
      blocks.push({ kind: "p", lines: [line] });
    }
  }

  return (
    <div className="answer-text">
      {blocks.map((block, index) => {
        // (the actions of the answer come just after its first line, where the pointer is)
        const first = (i) => index === 0 && i === 0 && after;
        if (block.kind === "ol") return <ol key={index}>{block.lines.map((item, i) => <li key={i}><span className="words">{highlight(typeset(item, said))}</span>{first(i)}</li>)}</ol>;
        if (block.kind === "ul") return <ul key={index}>{block.lines.map((item, i) => <li key={i}><span className="words">{highlight(typeset(item, said))}</span>{first(i)}</li>)}</ul>;
        if (block.kind === "reply") return <div key={index} className="reply">{block.lines.join("\n")}</div>;
        return (
          <p key={index}>
            <span className="words">{highlight(typeset(block.lines[0], said))}</span>
            {first(0)}
          </p>
        );
      })}
    </div>
  );
}

// "now", "5 minutes ago", "3 hours ago", "yesterday" in the reader's language, then the date
const ago = new Intl.RelativeTimeFormat(language, { numeric: "auto" });
function sentAgo(time, now) {
  const minutes = Math.floor((now - time) / 60000);
  if (minutes < 1) return ago.format(0, "second");
  if (minutes < 60) return ago.format(-minutes, "minute");
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return ago.format(-hours, "hour");
  if (hours < 48) return ago.format(-1, "day");
  return formatTime(time, { month: "short", day: "numeric", year: new Date(time).getFullYear() === new Date(now).getFullYear() ? undefined : "numeric" });
}

// The time of every request moves on together, once a minute
const clocks = new Set();
setInterval(() => clocks.forEach((tick) => tick(Date.now())), 30000);
function useNow() {
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    clocks.add(setNow);
    return () => clocks.delete(setNow);
  }, []);
  return now;
}

// Edit in place, in the bubble itself: Enter sends the new words, Escape keeps the old ones
// The request edited in place: its words where they were, a number for each of its lines, as the lines of the page
function EditBox({ text, onSend, onCancel, busy }) {
  const [value, setValue] = useState(text);
  const box = useRef(null);

  useEffect(() => {
    const field = box.current;
    if (!field) return;
    field.focus();
    field.setSelectionRange(field.value.length, field.value.length);
  }, []);

  useLayoutEffect(() => {
    const field = box.current;
    if (!field) return;
    field.style.height = "auto";
    field.style.height = `${field.scrollHeight}px`;
  }, [value]);

  const canSend = !busy && value.trim() && value.trim() !== text.trim();

  return (
    <>
      <div className="bubble editing">
        {/* The same words under the field, unseen, wrapped as the field wraps them: their lines carry the numbers */}
        <div className="edit-lines" aria-hidden="true">
          {value.split("\n").map((line, index) => (
            <span key={index} className="line">
              {line}
            </span>
          ))}
        </div>
        <textarea
          ref={box}
          value={value}
          rows={1}
          onChange={(event) => setValue(event.target.value)}
          onKeyDown={(event) => {
            if (event.key === "Escape") onCancel();
            if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) {
              event.preventDefault();
              if (canSend) onSend(value.trim());
            }
          }}
          aria-label={t("Edit request")}
        />
      </div>
      <div className="edit-actions">
        <span className="edit-info" data-tip={t("Replaces this message and what follows")} aria-label={t("Replaces this message and what follows")} tabIndex={0}>
          <Info size={14} />
        </span>
        <button className="edit-cancel" onClick={onCancel}>
          {t("Cancel")}
        </button>
        <button className="edit-send" disabled={!canSend} onClick={() => onSend(value.trim())}>
          {t("Send")}
        </button>
      </div>
    </>
  );
}

export function Request({ message, busy, onEdit }) {
  const [editing, setEditing] = useState(false);
  const [copied, setCopied] = useState(false);
  const timer = useRef(null);
  useEffect(() => () => clearTimeout(timer.current), []);

  function copy() {
    navigator.clipboard
      ?.writeText(message.text)
      .then(() => {
        setCopied(true);
        clearTimeout(timer.current);
        timer.current = setTimeout(() => setCopied(false), 1500);
      })
      .catch(() => {});
  }

  const now = useNow();
  const exact = formatTime(message.at, { dateStyle: "full", timeStyle: "short" });

  return (
    <div className={`request ${editing ? "is-editing" : ""}`} data-message={message.id}>
      {/* A reply to words of the conversation: the words answered, quoted at the top of the request, under who said
          them, as a chat quotes them */}
      {message.quote?.text && (
        <blockquote className="request-quote">
          <span className="request-quote-who">{message.quote.said === "user" ? t("You") : "Lambek"}</span>
          <span className="request-quote-words">{message.quote.text}</span>
        </blockquote>
      )}
      {/* Only the message itself reacts to the pointer, not the empty width beside it */}
      <div className="request-body">
        {/* A mark in the margin of the line: a click asks it again */}
        {message.text && !editing && (
          <button
            className="gutter-run"
            disabled={busy}
            onClick={() => onEdit?.(message.text, message.attachments ?? [])}
            data-tip={t("Ask again")}
            aria-label={t("Ask again")}
          >
            <Play size={16} strokeWidth={2} />
          </button>
        )}
        {message.attachments?.length > 0 && (
          <div className="request-files">
            {message.attachments.map((file) =>
              file.isImage && file.preview ? (
                <img key={file.path} src={file.preview} alt={file.name} title={file.path} />
              ) : (
                <div key={file.path} className="file" title={file.path}>
                  {file.isFolder ? <Folder size={15} /> : <FileText size={15} />}
                  <span className="file-name">{file.name}</span>
                  {(file.isFolder || file.extension) && <span className="file-type">{file.isFolder ? t("folder") : file.extension}</span>}
                </div>
              ),
            )}
          </div>
        )}
        {message.text &&
          (editing ? (
            <EditBox
              text={message.text}
              busy={busy}
              onCancel={() => setEditing(false)}
              onSend={(text) => {
                setEditing(false);
                onEdit?.(text, message.attachments ?? []);
              }}
            />
          ) : (
            // (one line of the page for each line of the request, each with its number)
            <div className="bubble">
              {message.text.split("\n").map((line, index) => (
                <span key={index} className="line">
                  {line}
                </span>
              ))}
            </div>
          ))}

        {/* On hover: when it was sent, then edit and copy */}
        {!editing && (
          <div className="request-actions">
            <time dateTime={new Date(message.at).toISOString()} title={exact}>
              {sentAgo(message.at, now)}
            </time>
            {message.text && (
              <>
                <button
                  onClick={() => setEditing(true)}
                  data-tip={t("Edit")}
                  aria-label={t("Edit")}
                >
                  <TbEdit size={15} />
                </button>
                <button onClick={copy} data-tip={copied ? t("Copied") : t("Copy")} aria-label={t("Copy")}>
                  {copied ? <CheckArc size={15} /> : <CopySlot size={15} />}
                </button>
              </>
            )}
          </div>
        )}
      </div>
    </div>
  );
}

// A message sent while Lambek works: a line of the page written as a comment, "// …", until it goes; what waits goes
// together, in one request. On its words, like any request, what can be done until then: take it back to change it,
// copy it, remove it; under the last one, always, the keys that send all of it now (Ctrl+Enter in the box)
export function WaitingRequest({ item, last, onEdit, onRemove }) {
  const [copied, copy] = useCopy();
  return (
    <div className="request waiting">
      <div className="request-body">
        <div className="bubble">
          {item.text.split("\n").map((line, index) => (
            <span key={index} className="line">
              {`// ${line}`}
            </span>
          ))}
        </div>
        <div className="request-actions">
          <button onClick={onEdit} data-tip={t("Edit")} aria-label={t("Edit")}>
            <TbEdit size={15} />
          </button>
          <button onClick={() => copy(item.text)} data-tip={copied ? t("Copied") : t("Copy")} aria-label={t("Copy")}>
            {copied ? <CheckArc size={15} /> : <CopySlot size={15} />}
          </button>
          <button onClick={onRemove} data-tip={t("Remove")} aria-label={t("Remove")}>
            <X size={15} />
          </button>
        </div>
      </div>
      {/* Under the last one, always there: how to send all of it now (a hint, not an action, not a line of the page) */}
      {last && (
        <p className="waiting-hint">
          <span>{t("Send now")}</span>
          <kbd className="keycap">{keys("Ctrl")}</kbd>
          <kbd className="keycap" aria-label={keys("Enter")}>
            <PiArrowElbowDownLeftBold size={11} />
          </kbd>
        </p>
      )}
    </div>
  );
}

// Copy a text, with a check for a moment
function useCopy() {
  const [copied, setCopied] = useState(false);
  const timer = useRef(null);
  useEffect(() => () => clearTimeout(timer.current), []);
  function copy(text) {
    navigator.clipboard
      ?.writeText(text)
      .then(() => {
        setCopied(true);
        clearTimeout(timer.current);
        timer.current = setTimeout(() => setCopied(false), 1500);
      })
      .catch(() => {});
  }
  return [copied, copy];
}

// Where an answer about the world comes from: one chip for each thing of Wikidata it read; under the pointer or the
// keyboard, the exact facts read about it, so checking takes no click; a click opens it in Wikidata
function Sources({ sources, read }) {
  return (
    <p className="sources">
      <span>{t("Read in Wikidata:")}</span>
      {sources.map((source) => {
        const facts = (read ?? []).filter((fact) => new RegExp(`\\b${source.id}\\b`).test(fact));
        return (
          <button key={source.id} className="source" onClick={() => openUrl(`https://www.wikidata.org/wiki/${source.id}`)} data-tip={facts.join("\n") || source.id} aria-label={`${source.label || source.id}: ${facts.join(", ") || source.id}`}>
            {source.label || source.id}
          </button>
        );
      })}
    </p>
  );
}

// The lines of an answer that carry a number in the margin
const NUMBERED = ".answer-text p, .answer-text li, .reply, .error, .note, .reading";

// An answer without the questions asked over the chat box (a list left empty goes too); a request proposed in place of
// one not understood keeps only that it was not understood
function withoutQuestions(text, plan) {
  if (plan?.suggestion && !plan.steps?.some((step) => step.action)) return t("I did not understand it as it is written.");
  let rest = text ?? "";
  for (const question of (plan?.steps ?? []).flatMap((step) => step.questions ?? [])) rest = rest.split(question).join("");
  return rest
    .split("\n")
    .filter((line) => !/^\s*[-•]?\s*$/.test(line))
    .join("\n")
    .trim();
}

export function Answer({ message, before = null, onSelectStep, onReact, asked = false }) {
  const now = useNow();
  const [copied, copy] = useCopy();
  // The emoji to react with, open under its button
  const [picking, setPicking] = useState(null);
  // An answer folds to its first line, as a block of code folds; the lines it hides keep their
  // numbers, so the lines after it keep theirs
  const [folded, setFolded] = useState(0);
  const [lines, setLines] = useState(0);
  const box = useRef(null);
  const { plan, simulation, execution } = message;
  // After an error, the plan's own words, not an invitation to go on
  const said = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
  // While its question is asked over the chat box, it is said there only: the answer keeps the rest ("I need one more
  // detail."), and says it all again once answered, for what comes after it to be read
  const text = asked ? withoutQuestions(said, plan) : said;
  const busy = Boolean(message.busy);

  // What Copy takes: the words, or else the rows of the result, one path per line
  const rows = (execution?.steps ?? []).flatMap((step) => (Array.isArray(step.output) ? step.output : []));
  const copyText =
    text ||
    rows
      .map((row) => (row && typeof row === "object" ? (row.FullName ?? row.Path ?? row.Name ?? Object.values(row).join("\t")) : String(row)))
      .join("\n");

  useLayoutEffect(() => {
    if (!folded) setLines(box.current?.querySelectorAll(NUMBERED).length ?? 0);
  });

  // On hover: when it answered, then copy (asking again is in the margin of the request); just after the first line of
  // the answer, where the pointer is, or after its error, or else at the top right of what it shows
  const actions = busy ? null : (
    <div className="answer-actions">
      <time dateTime={new Date(message.at).toISOString()} title={formatTime(message.at, { dateStyle: "full", timeStyle: "short" })}>
        {sentAgo(message.at, now)}
      </time>
      {copyText && (
        <button onClick={() => copy(copyText)} data-tip={copied ? t("Copied") : t("Copy")} aria-label={t("Copy")}>
          {copied ? <CheckArc size={15} /> : <CopySlot size={15} />}
        </button>
      )}
      {onReact && (
        <button
          onClick={(event) => {
            const box = event.currentTarget.getBoundingClientRect();
            setPicking({ x: box.left, y: box.bottom + 6, top: box.top });
          }}
          data-tip={t("React")}
          aria-label={t("React")}
          aria-expanded={Boolean(picking)}
        >
          <SmilePlus size={15} />
        </button>
      )}
    </div>
  );
  // The reaction given: a badge on the bottom edge of the answer, under all it shows (tables, plans), as in a chat; a
  // click on it takes it back
  const reaction = message.reaction ? (
    <button className="answer-reaction" onClick={() => onReact?.(message, null)} data-tip={t("Take back")} aria-label={t("Reaction {0}, take it back", message.reaction)}>
      {message.reaction}
    </button>
  ) : null;
  const after = actions;
  const actionsAt = text ? "text" : message.error ? "error" : "top";

  return (
    <div className={`answer ${folded ? "folded" : ""}`} ref={box} style={folded ? { "--hidden": folded } : undefined} data-message={message.id}>
      {/* (only where folding hides something worth it: three lines or more under the first, not a sentence and its
          reading) */}
      {!busy && (lines > 3 || folded > 0) && (
        <button
          className="gutter-fold"
          onClick={() => setFolded(folded ? 0 : lines - 1)}
          aria-expanded={!folded}
          data-tip={folded ? t("Unfold") : t("Fold")}
          aria-label={folded ? t("Unfold") : t("Fold")}
        >
          {folded ? <ChevronRight size={14} /> : <ChevronDown size={14} />}
        </button>
      )}
      {actionsAt === "top" && after}
      {picking && (
        <EmojiPicker
          at={picking}
          onClose={() => setPicking(null)}
          onPick={(emoji) => {
            setPicking(null);
            onReact?.(message, emoji);
          }}
        />
      )}
      {message.chose && <p className="note">{t("Lambek chose: {0}", message.chose)}</p>}
      {text && <AnswerText text={text} said={plan?.language} after={after} />}
      {!busy && plan?.sources?.length > 0 && <Sources sources={plan.sources} read={plan.read} />}
      {message.error && (
        <p className="error">
          {message.error}
          {actionsAt === "error" && after}
        </p>
      )}
      {message.note && <p className="note">{message.note}</p>}
      {/* The plan, drawn where it is read, and while it is simulated or run: only when there is a shape to see, two
          steps or more (one step alone is the request itself, said again) */}
      {plan?.steps?.filter((step) => step.action).length > 1 && <PlanGraph message={message} before={before} />}
      {/* Where each server is, for a plan for two servers or more, written as their answers come */}
      <ServerRows message={message} />
      {!busy && <PlanActions message={message} />}

      {/* The status: one line that writes itself while Lambek works; once it is done, it stays only when something is
          missing (Lambek asks for it, or a step could not be read), closed, its steps under its arrow */}
      {busy && message.busy.progress ? (
        <Working word={message.busy.word} percent={message.busy.percent} progress />
      ) : (
        (busy || needsProof(message)) && <Reading message={message} onOpenStep={onSelectStep} />
      )}
      {reaction && <div className="answer-reactions">{reaction}</div>}
    </div>
  );
}
