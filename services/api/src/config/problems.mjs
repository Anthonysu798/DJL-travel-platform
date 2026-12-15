// Collects configuration problems by variable NAME. Values are never recorded, so a ConfigError
// message is always safe to print in logs, CI output and container orchestrator events.

export class ConfigError extends Error {
  /** @param {string} summary @param {Array<{variable:string, issue:string}>} problems */
  constructor(summary, problems) {
    const lines = problems.map(problem => '  - ' + problem.variable + ': ' + problem.issue);
    super(lines.length ? summary + '\n' + lines.join('\n') : summary);
    this.name = 'ConfigError';
    this.code = 'CONFIG_INVALID';
    this.problems = problems.map(problem => ({ ...problem }));
  }

  /** Variable names only, de-duplicated, for structured logs. */
  get variables() {
    return [...new Set(this.problems.map(problem => problem.variable))];
  }
}

export function problemCollector() {
  const problems = [];
  return {
    problems,
    missing(variable, issue = 'required but not set') { problems.push({ variable, issue }); },
    invalid(variable, issue) { problems.push({ variable, issue }); },
    get size() { return problems.length; },
  };
}
