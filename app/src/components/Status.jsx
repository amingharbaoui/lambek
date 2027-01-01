import { useEffect, useRef, useState } from "react";
import { t } from "../i18n.js";

// A stage may last a few milliseconds: each one is shown long enough to be read, and the last one said wins
const SHOWN = 500;

function useSteady(word) {
  const [shown, setShown] = useState(word);
  const since = useRef(performance.now());
  useEffect(() => {
    if (word === shown) return;
    const timer = setTimeout(
      () => {
        since.current = performance.now();
        setShown(word);
      },
      Math.max(0, SHOWN - (performance.now() - since.current)),
    );
    return () => clearTimeout(timer);
  }, [word, shown]);
  return shown;
}

// How long it has been at it, once there is a second to say
function Elapsed({ since }) {
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 250);
    return () => clearInterval(timer);
  }, []);
  const seconds = Math.floor((now - since) / 1000);
  if (seconds < 1) return null;
  return (
    <span className="status-time" aria-hidden="true">
      {seconds < 60 ? t("{0} s", seconds) : t("{0} min {1} s", Math.floor(seconds / 60), seconds % 60)}
    </span>
  );
}

// What Lambek does while it works, in words, and for how long (with the only progress bar of the app, when a long chat
// is made shorter)
export function Working({ word, since, percent, progress }) {
  const shown = useSteady(word);
  const value = Math.max(0, Math.min(100, Math.round(percent ?? 0)));

  return (
    <div className="status" role="status" aria-live="polite">
      <span className="status-word" title={shown}>
        {shown}
      </span>
      {progress ? (
        <span className="progress">
          <span className="progress-track">
            <span className="progress-fill" style={{ width: `${value}%` }} />
          </span>
          <span className="progress-value">{value}%</span>
        </span>
      ) : (
        since && <Elapsed since={since} />
      )}
    </div>
  );
}
