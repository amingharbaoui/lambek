import { useEffect, useRef, useState } from "react";
import { ArrowUp, FileText, Folder, Plus, Reply, X } from "lucide-react";
import { isDesktop, pickFiles } from "../lambek.js";
import { t } from "../i18n.js";
import { zoomNow } from "../zoom.js";

// What is selected on the page, as the browser draws it, in the color of a field (chat.css), and where its lines are, to
// place what opens over it
// Over the selection, where it starts: Reply. It opens a small box on the spot, the words selected quoted with who said
// them, and a field to answer them; what is sent is the question with the words quoted, as one would type it
export default function Selection({ page, onReply }) {
  const [blocks, setBlocks] = useState([]);
  const [chosen, setChosen] = useState(null);
  const [replying, setReplying] = useState(null);

  useEffect(() => {
    let frame = 0;

    function draw() {
      frame = 0;
      const area = page.current;
      const turns = area?.querySelector(".turns");
      const chosen = document.getSelection();
      if (!area || !turns || !chosen || chosen.rangeCount === 0 || chosen.isCollapsed) {
        setChosen(null);
        return setBlocks([]);
      }
      const range = chosen.getRangeAt(0);
      if (!turns.contains(range.commonAncestorContainer) && !range.intersectsNode(turns)) {
        setChosen(null);
        return setBlocks([]);
      }
      // (who said the words selected: the user, or Lambek)
      const start = range.startContainer instanceof Element ? range.startContainer : range.startContainer.parentElement;
      const said = start?.closest(".request") ? "user" : "lambek";
      const message = start?.closest("[data-message]")?.dataset.message ?? null;
      setChosen({ text: String(chosen).replace(/\s+/g, " ").trim(), said, message });

      // The pieces of text in the selection, each measured on its own (not the boxes of the elements around them)
      const pieces = [];
      const walker = document.createTreeWalker(turns, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        // (not the actions that come under the pointer: they are not part of what is written)
        if (!range.intersectsNode(node) || !node.textContent.trim() || node.parentElement?.closest(".answer-actions, .request-actions, button")) continue;
        const part = document.createRange();
        part.selectNodeContents(node);
        if (node === range.startContainer) part.setStart(node, range.startOffset);
        if (node === range.endContainer) part.setEnd(node, range.endOffset);
        for (const rect of part.getClientRects()) if (rect.width > 0.5) pieces.push(rect);
      }

      // One block per line: the pieces of a line joined, as high as the line
      // (the window measures in its own pixels, what is placed is written in those of the app, zoomed or not)
      const zoom = zoomNow();
      const line = (parseFloat(getComputedStyle(turns).lineHeight) || 24) * zoom;
      const box = area.getBoundingClientRect();
      const rows = [];
      for (const rect of pieces) {
        const middle = rect.top + rect.height / 2;
        const row = rows.find((item) => Math.abs(item.middle - middle) < line / 2);
        if (row) {
          row.left = Math.min(row.left, rect.left);
          row.right = Math.max(row.right, rect.right);
        } else {
          rows.push({ middle, left: rect.left, right: rect.right });
        }
      }
      setBlocks(
        rows.map((row) => ({
          top: (row.middle - line / 2 - box.top) / zoom + area.scrollTop,
          left: (row.left - box.left) / zoom + area.scrollLeft,
          width: (row.right - row.left) / zoom,
          height: line / zoom,
        })),
      );
    }

    const later = () => {
      if (!frame) frame = requestAnimationFrame(draw);
    };
    // A click where nothing can be selected (on the page between the lines, beside them, below them, or anywhere around
    // it) lets a selection of the page go: the browser keeps it there, the window being made
    // unselectable outside the words
    function release(event) {
      if (event.button !== 0 || event.shiftKey) return;
      const target = event.target instanceof Element ? event.target : null;
      if (!target || target.closest("button, a, input, textarea, select, [contenteditable]")) return;
      if (getComputedStyle(target).userSelect !== "none") return;
      const chosen = document.getSelection();
      const turns = page.current?.querySelector(".turns");
      if (!chosen || chosen.isCollapsed || chosen.rangeCount === 0 || !turns) return;
      if (turns.contains(chosen.getRangeAt(0).commonAncestorContainer) || chosen.getRangeAt(0).intersectsNode(turns)) chosen.removeAllRanges();
    }

    document.addEventListener("selectionchange", later);
    window.addEventListener("resize", later);
    document.addEventListener("mousedown", release);
    return () => {
      cancelAnimationFrame(frame);
      document.removeEventListener("selectionchange", later);
      window.removeEventListener("resize", later);
      document.removeEventListener("mousedown", release);
    };
  }, [page]);

  // The box of a reply, opened on what is selected
  const reply = () => setReplying({ ...chosen, blocks, range: document.getSelection().getRangeAt(0).cloneRange(), at: placeOf(blocks, page.current) });

  // While one replies, the words answered stay lit, though the field has taken the selection
  useEffect(() => {
    if (!replying || !window.CSS?.highlights || !window.Highlight) return;
    CSS.highlights.set("answered", new Highlight(replying.range));
    return () => CSS.highlights.delete("answered");
  }, [replying]);

  // The right click asks for the same box (App.jsx sends this event)
  useEffect(() => {
    const open = () => {
      if (chosen?.text && blocks.length > 0) reply();
    };
    window.addEventListener("lambek:reply", open);
    return () => window.removeEventListener("lambek:reply", open);
  }, [chosen, blocks, page]);

  const first = blocks[0];
  return (
    <>
      {onReply && first && chosen?.text && !replying && (
        <button
          className="selection-reply"
          // (above the first line selected; under the last one when there is no room above)
          style={first.top >= 36 ? { top: first.top - 36, left: first.left } : { top: blocks.at(-1).top + blocks.at(-1).height + 6, left: blocks.at(-1).left }}
          // (pressed without taking the selection away)
          onMouseDown={(event) => event.preventDefault()}
          onClick={reply}
        >
          <span>{t("Reply")}</span>
          <Reply size={15} />
        </button>
      )}
      {onReply && replying && (
        <ReplyBox
          quote={replying}
          onClose={() => setReplying(null)}
          onSend={(text, files) => {
            onReply({ text: replying.text, said: replying.said, message: replying.message }, text, files);
            setReplying(null);
            document.getSelection()?.removeAllRanges();
          }}
        />
      )}
    </>
  );
}

// Where the box opens: under the last line selected, kept inside the page
function placeOf(blocks, area) {
  const last = blocks.at(-1);
  const width = Math.min(440, (area?.clientWidth ?? 480) - 24);
  const room = (area?.scrollLeft ?? 0) + (area?.clientWidth ?? width) - width - 12;
  return { top: last.top + last.height + 6, left: Math.max(12, Math.min(blocks[0].left, room)), width };
}

// The box of a reply: the words quoted, under who said them, then a field and the files that go with it (to back what
// is said: a log, a screenshot); Enter sends, Shift+Enter goes to the next line, Escape or a click outside closes it
function ReplyBox({ quote, onClose, onSend }) {
  const [text, setText] = useState("");
  const [files, setFiles] = useState([]);
  const attach = async () => {
    const picked = await pickFiles("files");
    if (picked.length) setFiles((current) => [...current, ...picked.filter((file) => !current.some((other) => other.path === file.path))]);
    field.current?.focus();
  };
  const box = useRef(null);
  const field = useRef(null);

  useEffect(() => {
    field.current?.focus();
    const close = (event) => {
      if (event.type === "keydown" ? event.key === "Escape" : !box.current?.contains(event.target)) onClose();
    };
    document.addEventListener("mousedown", close);
    document.addEventListener("keydown", close);
    return () => {
      document.removeEventListener("mousedown", close);
      document.removeEventListener("keydown", close);
    };
  }, [onClose]);

  // (the field grows with what is written, up to a few lines)
  useEffect(() => {
    const element = field.current;
    if (!element) return;
    element.style.height = "auto";
    element.style.height = `${Math.min(element.scrollHeight, 120)}px`;
  }, [text]);

  const send = () => (text.trim() || files.length > 0) && onSend(text.trim(), files);
  return (
    <div className="reply-box" ref={box} role="dialog" aria-label={t("Reply")} style={{ top: quote.at.top, left: quote.at.left, width: quote.at.width }}>
      <blockquote className="reply-quote">
        <span className="reply-who">{quote.said === "user" ? t("You") : "Lambek"}</span>
        <span className="reply-words">{quote.text}</span>
      </blockquote>
      {files.length > 0 && (
        <div className="reply-files">
          {files.map((file) => (
            <span key={file.path} className="reply-file" title={file.path}>
              {file.isFolder ? <Folder size={13} /> : <FileText size={13} />}
              <span className="reply-file-name">{file.name}</span>
              <button onClick={() => setFiles((current) => current.filter((other) => other.path !== file.path))} aria-label={t("Remove {0}", file.name)}>
                <X size={12} />
              </button>
            </span>
          ))}
        </div>
      )}
      <div className="reply-field">
        {isDesktop && (
          <button className="reply-attach" onClick={attach} aria-label={t("Add a file")} data-tip={t("Add a file")}>
            <Plus size={16} />
          </button>
        )}
        <textarea
          ref={field}
          rows={1}
          value={text}
          placeholder={t("Reply to Lambek…")}
          onChange={(event) => setText(event.target.value)}
          onKeyDown={(event) => {
            if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) {
              event.preventDefault();
              send();
            }
          }}
        />
        <button className="reply-send" disabled={!text.trim() && files.length === 0} onClick={send} aria-label={t("Send")} data-tip={t("Send")}>
          <ArrowUp size={16} />
        </button>
      </div>
    </div>
  );
}
