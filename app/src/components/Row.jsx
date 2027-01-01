// One line of a page of the settings: what it is and what it does, then its button
export default function Row({ title, about, children }) {
  return (
    <div className="setting-row">
      <div className="setting-what">
        <span>{title}</span>
        <small>{about}</small>
      </div>
      {children}
    </div>
  );
}
