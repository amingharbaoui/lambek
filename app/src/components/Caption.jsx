// The line over a drawing that says what it is ("3 steps done on LNX01."): short, made from the same data as the
// drawing, never a sentence about itself. Written once it is there, and written again in place when it changes
export default function Caption({ text }) {
  if (!text) return null;
  return (
    <p className="graph-caption">
      <span key={text} className="caption-write">
        {text}
      </span>
    </p>
  );
}

// Where a plan works: "LNX01 and WIN01", "12 servers", or this computer
export function placeOf(say, names) {
  if (names.length === 0) return say("this computer");
  // (many servers: their number, the names would make the line too long to read)
  if (names.length > 4) return say("{0} servers", names.length);
  return names.length > 1 ? `${names.slice(0, -1).join(", ")} ${say("and")} ${names.at(-1)}` : names[0];
}
