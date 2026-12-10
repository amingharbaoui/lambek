import { useEffect, useState } from "react";

// The selection on the page, drawn as an editor draws it: one block per line, the full height of the line, a little
// rounded, in one blue, redrawn at each frame while the pointer moves. The browser's own selection is made clear on the
// page (it can neither round nor take the height of a line), this layer goes over the words, light enough to read them
export default function Selection({ page }) {
  const [blocks, setBlocks] = useState([]);

  useEffect(() => {
    let frame = 0;

    function draw() {
      frame = 0;
      const area = page.current;
      const turns = area?.querySelector(".turns");
      const chosen = document.getSelection();
      if (!area || !turns || !chosen || chosen.rangeCount === 0 || chosen.isCollapsed) return setBlocks([]);
      const range = chosen.getRangeAt(0);
      if (!turns.contains(range.commonAncestorContainer) && !range.intersectsNode(turns)) return setBlocks([]);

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
      const line = parseFloat(getComputedStyle(turns).lineHeight) || 24;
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
          top: row.middle - line / 2 - box.top + area.scrollTop,
          left: row.left - box.left + area.scrollLeft - 2,
          width: row.right - row.left + 4,
          height: line,
        })),
      );
    }

    const later = () => {
      if (!frame) frame = requestAnimationFrame(draw);
    };
    // A click where nothing can be selected (on the page between the lines, beside them, below them, or anywhere around
    // it) lets a selection of the page go, as in an editor: the browser keeps it there, the window being made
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

  return (
    <div className="selection" aria-hidden="true">
      {blocks.map((block, index) => (
        <span key={index} style={{ top: block.top, left: block.left, width: block.width, height: block.height }} />
      ))}
    </div>
  );
}
