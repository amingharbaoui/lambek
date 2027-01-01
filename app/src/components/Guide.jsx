import { Fragment } from "react";
import { ChevronDown } from "lucide-react";
import CodeBlock from "./CodeBlock.jsx";

// How to do something, closed under its name: its steps in words, each with what to copy or the parts it is about, if any
export default function Guide({ icon: Icon, title, steps, onOpen }) {
  return (
    <details className="guide" onToggle={(event) => event.currentTarget.open && onOpen?.()}>
      <summary className="setting-row server-row">
        <Icon size={18} aria-hidden="true" />
        <div className="server-what">
          <b>{title}</b>
        </div>
        <ChevronDown size={16} className="guide-chevron" aria-hidden="true" />
      </summary>
      <ol>
        {steps.map(([text, code, parts]) => (
          <li key={text}>
            {text}
            {code && <CodeBlock code={code} />}
            {parts && (
              <dl className="guide-parts">
                {parts.map(([name, what]) => (
                  <Fragment key={name}>
                    <dt>{name}</dt>
                    <dd>{what}</dd>
                  </Fragment>
                ))}
              </dl>
            )}
          </li>
        ))}
      </ol>
    </details>
  );
}
