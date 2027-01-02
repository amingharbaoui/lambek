import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { FileText, Folder, Info, RotateCcw, SmilePlus, X } from "lucide-react";
import EmojiPicker from "./EmojiPicker.jsx";
import { TbEdit } from "react-icons/tb";
import { PiArrowElbowDownLeftBold } from "react-icons/pi";
import { CheckArc, CopySlot } from "./Icons.jsx";
import CodeBlock from "./CodeBlock.jsx";
import { Working } from "./Status.jsx";
import PlanActions from "./PlanActions.jsx";
import PlanGraph from "./PlanGraph.jsx";
import ServerRows from "./ServerRows.jsx";
import { language, sayIn, t, typeset } from "../i18n.js";
import { languageOf, Talk } from "../talk.js";
import { keys } from "../platform.js";
import { formatTime } from "../clock.js";
import { boxOf } from "../zoom.js";

const REPLY = /(replied:|a répondu :)$/;

// What the punctuation of an answer already says is also seen, in every language: in bold, the word defined ("server":)
// and the short word before a colon that opens a line, its verdict ("Oui :"); in italics, what is in brackets at the start
// of a line, the kind of a word, or fills it, where the answer comes from. The words of courtesy that open the result of
// an action ("Here you go:") stay plain
function marked(text, { acts, request, names, alone }) {
  const aside = text.match(/^(\([^()]+\))(?=\s|$)(.*)$/);
  if (aside) {
    return (
      <>
        <i>{aside[1]}</i>
        {aside[2]}
      </>
    );
  }
  const defined = text.match(/^(?:"([^"]+)"|[«“„]\s?([^»”“]+?)\s?[»”“])\s?:$/);
  if (defined) return <b>{defined[1] ?? defined[2]}</b>;
  if (acts) return text;
  const label = text.match(/^([^:.!?\d"«“„]{1,24}?)(\s?:)(\s.*)$/);
  if (!label) return told(text, request, names, alone);
  return (
    <>
      <b>{label[1]}</b>
      {label[2]}
      {told(label[3], request, names, false)}
    </>
  );
}

// What answers the question is what it did not say: the names Lambek read ("Tokyo") and the numbers ("84", "20 h 20")
// that are in the answer and not in the request, in bold. The numbers count only in an answer of one line: elsewhere, and
// in brackets, they are details. More than two bold parts in a line would show nothing
const NUMBER = /\([^)]*\)|\d+(?:[\s.,:\u00a0\u202f]\d+)*(?:\s?h(?:\s?\d+)?\b|\s?[AP]M\b)?/g;
const plainly = (text) => text.toLowerCase().replace(/[\u00a0\u202f]/g, " ");
function told(text, request, names, alone) {
  if (!request) return text;
  const asked = plainly(request);
  const parts = [];
  for (const name of names) {
    const at = text.indexOf(name);
    if (at >= 0 && !asked.includes(plainly(name))) parts.push([at, at + name.length]);
  }
  for (const found of alone ? text.matchAll(NUMBER) : []) {
    const [number] = found;
    if (number.startsWith("(") || asked.match(new RegExp(`(?<!\\d)${plainly(number).replace(/[.+*?^$()[\]{}|\\]/g, "\\$&")}(?!\\d)`))) continue;
    if (!parts.some(([from, to]) => found.index < to && found.index + number.length > from)) parts.push([found.index, found.index + number.length]);
  }
  if (parts.length === 0 || parts.length > 2) return text;
  parts.sort((a, b) => a[0] - b[0]);
  let last = 0;
  const out = parts.flatMap(([from, to]) => {
    const piece = [text.slice(last, from), <b key={from}>{text.slice(from, to)}</b>];
    last = to;
    return piece;
  });
  return [...out, text.slice(last)];
}

// Plain text from the engine: numbered steps, bullets, code between two lines of ```, and server replies
function AnswerText({ text, said, acts, request, sources }) {
  const context = { acts, request, names: (sources ?? []).map((source) => source.label).filter(Boolean), alone: !text.includes("\n") };
  const lines = text.split("\n");
  const blocks = [];

  for (let index = 0; index < lines.length; index++) {
    const line = lines[index];
    const last = blocks.at(-1);

    if (line.startsWith("```")) {
      const end = lines.findIndex((other, at) => at > index && other.startsWith("```"));
      const close = end < 0 ? lines.length : end;
      blocks.push({ kind: "code", lines: lines.slice(index + 1, close) });
      index = close;
      continue;
    }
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

  // (each line comes in after the one before it: its place in the answer)
  let row = 0;
  return (
    <div className="answer-text">
      {blocks.map((block, index) => {
        if (block.kind === "ol") return <ol key={index}>{block.lines.map((item, i) => <li key={i} style={{ "--row": row++ }}><span className="words">{marked(typeset(item, said), context)}</span></li>)}</ol>;
        if (block.kind === "ul") return <ul key={index}>{block.lines.map((item, i) => <li key={i} style={{ "--row": row++ }}><span className="words">{marked(typeset(item, said), context)}</span></li>)}</ul>;
        if (block.kind === "code") return <CodeBlock key={index} code={block.lines.join("\n")} />;
        if (block.kind === "reply") return <div key={index} className="reply">{block.lines.join("\n")}</div>;
        return (
          <p key={index} style={{ "--row": row++ }}>
            <span className="words">{marked(typeset(block.lines[0], said), context)}</span>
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

// Whether a message is new on the screen (it comes in), or was already there (a chat opened again: nothing moves)
function useFresh(message) {
  return useRef(Boolean(message.busy) || Date.now() - (message.at ?? 0) < 1500).current;
}

// Edit in place, in the bubble itself: Enter sends the new words, Escape keeps the old ones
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
  const fresh = useFresh(message);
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
    <div className={`request ${editing ? "is-editing" : ""} ${fresh ? "fresh" : ""} ${message.waiting ? "later" : ""}`} data-message={message.id}>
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
            <div className="bubble">{message.text}</div>
          ))}

        {/* On hover: when it was sent, then ask again, edit and copy */}
        {!editing && (
          <div className="request-actions">
            <time dateTime={new Date(message.at).toISOString()} title={exact}>
              {sentAgo(message.at, now)}
            </time>
            {message.text && (
              <>
                <button disabled={busy} onClick={() => onEdit?.(message.text, message.attachments ?? [])} data-tip={t("Ask again")} aria-label={t("Ask again")}>
                  <RotateCcw size={14} />
                </button>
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

// A message sent while Lambek works: a bubble in a lighter ink until it goes; what waits goes
// together, in one request. On its words, like any request, what can be done until then: take it back to change it,
// copy it, remove it; under the last one, always, a button that sends all of it now (Ctrl+Enter in the box)
export function WaitingRequest({ item, last, onEdit, onRemove, onSendNow }) {
  const [copied, copy] = useCopy();
  return (
    <div className="request waiting fresh">
      <div className="request-body">
        <div className="bubble">
          {item.text}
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
      {/* Under the last one, always there: a button that sends all of it now, its keys written in it */}
      {last && (
        <button className="send-now" onClick={onSendNow}>
          <span>{t("Send now")}</span>
          <kbd className="keycap">{keys("Ctrl")}</kbd>
          <kbd className="keycap" aria-label={keys("Enter")}>
            <PiArrowElbowDownLeftBold size={11} />
          </kbd>
        </button>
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

// An answer without the questions asked over the chat box (a list left empty goes too); a request proposed in place of
// one not understood keeps only that it was not understood
function withoutQuestions(text, plan, say) {
  if (plan?.suggestion && !plan.steps?.some((step) => step.action)) return say("I did not understand.");
  let rest = text ?? "";
  for (const question of (plan?.steps ?? []).flatMap((step) => step.questions ?? [])) rest = rest.split(question).join("");
  return rest
    .split("\n")
    .filter((line) => !/^\s*[-•]?\s*$/.test(line))
    .join("\n")
    .trim();
}

export function Answer({ message, before = null, onReact, asked = false, chatLanguage = null }) {
  const spoken = languageOf(message, chatLanguage);
  const say = sayIn(spoken);
  const fresh = useFresh(message);
  const now = useNow();
  const [copied, copy] = useCopy();
  // The emoji to react with, open under its button
  const [picking, setPicking] = useState(null);
  const { plan, simulation, execution } = message;
  // After an error, the plan's own words, not an invitation to go on
  const said = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
  // While its question is asked over the chat box, it is said there only: the answer keeps the rest ("I need one more
  // detail."), and says it all again once answered, for what comes after it to be read
  const text = asked ? withoutQuestions(said, plan, say) : said;
  const busy = Boolean(message.busy);

  // What Copy takes: the words, or else the rows of the result, one path per line
  const rows = (execution?.steps ?? []).flatMap((step) => (Array.isArray(step.output) ? step.output : []));
  const copyText =
    text ||
    rows
      .map((row) => (row && typeof row === "object" ? (row.FullName ?? row.Path ?? row.Name ?? Object.values(row).join("\t")) : String(row)))
      .join("\n");

  // On hover, under the answer: when it answered, then copy and react. The reaction given takes the place of its button
  // and stays in view, as in any conversation; a click takes it back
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
      {message.reaction ? (
        <button className="reacted" onClick={() => onReact?.(message, null)} data-tip={t("Take back")} aria-label={t("Reaction {0}, take it back", message.reaction)}>
          {message.reaction}
        </button>
      ) : onReact && (
        <button
          onClick={(event) => {
            const box = boxOf(event.currentTarget);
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
  return (
    <Talk value={spoken}>
      <div className={`answer ${fresh ? "fresh" : ""}`} data-message={message.id}>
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
        {/* Asked again after a more urgent message: the words it answers, which are further up */}
        {message.answers && (
          <blockquote className="request-quote">
            <span className="request-quote-who">{t("You")}</span>
            <span className="request-quote-words">{message.answers.text}</span>
          </blockquote>
        )}
        {message.chose && <p className="note">{say("Lambek chose: {0}", message.chose)}</p>}
        {text && <AnswerText text={text} said={spoken} acts={plan?.steps?.some((step) => step.action)} request={message.request} sources={plan?.sources} />}
        {message.error && (
          <p className="error">{message.error}</p>
        )}
        {message.note && <p className="note">{message.note}</p>}
        {/* The plan, drawn where it is read, and while it is simulated or run: only when there is a shape to see, two
            steps or more (one step alone is the request itself, said again) */}
        {plan?.steps?.filter((step) => step.action).length > 1 && <PlanGraph message={message} before={before} />}
        {/* Where each server is, for a plan for two servers or more, written as their answers come */}
        <ServerRows message={message} />
        {!busy && <PlanActions message={message} />}

        {/* The status: what Lambek does, only while it does it */}
        {busy && <Working word={message.busy.word} since={message.busy.since} percent={message.busy.percent} progress={message.busy.progress} />}
        {actions}
      </div>
    </Talk>
  );
}
