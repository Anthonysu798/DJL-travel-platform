import { useCopy } from "#copy";
import { Clock, Fingerprint, Audit } from "@/components/icons";
import { StaffLogin } from "./session-controls";

// Facts from the staff access rules, shown beside the sign-in card. The rules are enforced by the
// server; nothing here is interactive. The rings, mark and icons are decorative, but the statement
// and facts are visible information, so they stay readable by assistive technology.
const facts = [
  { icon: Fingerprint, text: "A registered passkey is required to sign in" },
  { icon: Clock, text: "Sessions close after 15 idle minutes" },
  { icon: Audit, text: "Every staff action is recorded in the audit history" },
];

export function SignInView() {
  const tx=useCopy();
  return (
    <div className="signin-layout">
      <div className="signin-column">
        <div className="signin-intro">
          <h1 className="page-title signin-title">{tx("Staff workspace")}</h1>
        </div>
        <StaffLogin />
      </div>
      <div className="signin-panel on-ink">
        <div className="signin-panel-head">
          <p className="signin-statement">{tx("Travel operations")}</p>
        </div>
        <ul className="signin-facts">
          {facts.map(({ icon: Icon, text }) => (
            <li key={text}>
              <span className="signin-fact-icon" aria-hidden="true">
                <Icon aria-hidden size={18} />
              </span>
              {tx(text)}
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}
