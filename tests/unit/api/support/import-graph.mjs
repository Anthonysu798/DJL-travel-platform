import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';

// Static import walker for the unit-test guard. It follows relative specifiers in import/export-from
// statements and literal dynamic imports, and reports any path that reaches a forbidden module.
const specifiers = /(?:^|[\s;])(?:import|export)\s[^'"]*?from\s*['"]([^'"]+)['"]|(?:^|[\s;])import\s*['"]([^'"]+)['"]|import\(\s*['"]([^'"]+)['"]\s*\)/g;

// JSDoc types such as {import('pg').Pool} are not imports, so comments are removed first.
export function withoutComments(source) {
  return source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|[^:'"`\\])\/\/.*$/gm, '$1');
}

export function importsOf(source) {
  const found = [];
  for (const match of withoutComments(source).matchAll(specifiers)) found.push(match[1] ?? match[2] ?? match[3]);
  return found;
}

/**
 * @param {string} entry absolute path of the starting module
 * @param {(specifier: string, file: string) => boolean} isForbidden
 * @param {{read?: (file: string) => string, exists?: (file: string) => boolean}} io
 * @returns {string[][]} each forbidden import chain, starting at `entry`
 */
export function forbiddenChains(entry, isForbidden, { read = file => readFileSync(file, 'utf8'), exists = existsSync } = {}) {
  const chains = [];
  const seen = new Set();
  const visit = (file, chain) => {
    if (seen.has(file)) return;
    seen.add(file);
    for (const specifier of importsOf(read(file))) {
      const relative = specifier.startsWith('.') || specifier.startsWith('/');
      const target = relative ? resolve(dirname(file), specifier) : specifier;
      if (isForbidden(specifier, target)) {
        chains.push([...chain, target]);
        continue;
      }
      if (relative && /\.m?js$/.test(target) && exists(target)) visit(target, [...chain, target]);
    }
  };
  visit(entry, [entry]);
  return chains;
}

const namedImport = /(?:^|[\s;])import\s+([^'";]*?)\s+from\s*['"]([^'"]+)['"]|import\(\s*['"]([^'"]+)['"]\s*\)/g;

/**
 * The bindings each specifier is imported for: named imports by their exported name, 'default', or '*' for a
 * namespace import or a dynamic import (both can reach every export).
 * @param {string} source
 * @returns {Map<string, string[]>}
 */
export function importedNames(source) {
  const found = new Map();
  const add = (specifier, names) => found.set(specifier, [...(found.get(specifier) ?? []), ...names]);
  for (const match of withoutComments(source).matchAll(namedImport)) {
    if (match[3]) { add(match[3], ['*']); continue; }
    const clause = match[1].trim();
    const names = [];
    const braces = /\{([^}]*)\}/.exec(clause);
    if (braces) {
      for (const part of braces[1].split(',').map(item => item.trim()).filter(Boolean)) names.push(part.split(/\s+as\s+/)[0].trim());
    }
    const outside = clause.replace(/\{[^}]*\}/, '').split(',').map(item => item.trim()).filter(Boolean);
    for (const part of outside) names.push(part.startsWith('*') ? '*' : 'default');
    add(match[2], names);
  }
  return found;
}

/** True when the source loads node:child_process (static or dynamic import, or require). */
export function usesChildProcess(source) {
  return /['"](?:node:)?child_process['"]/.test(withoutComments(source));
}

const childFunctions = ['spawn', 'spawnSync', 'exec', 'execSync', 'execFile', 'execFileSync', 'fork'];
const childModule = String.raw`['"](?:node:)?child_process['"]`;

// The text between a call's parentheses, skipping string and template literals.
function callArguments(code, open) {
  let depth = 0;
  for (let index = open; index < code.length; index++) {
    const char = code[index];
    if (char === '"' || char === "'" || char === '`') {
      for (index++; index < code.length && code[index] !== char; index++) if (code[index] === '\\') index++;
    } else if (char === '(') depth++;
    else if (char === ')' && --depth === 0) return code.slice(open + 1, index);
  }
  return code.slice(open + 1);
}

/**
 * Every call to a node:child_process function that a statically imported binding makes (named imports, renamed
 * ones, and default or namespace imports used as ns.spawn(...)), with the text of its arguments.
 * @param {string} source
 * @returns {{callee: string, args: string}[]}
 */
export function childProcessCalls(source) {
  const code = withoutComments(source);
  const callees = [];
  for (const match of code.matchAll(new RegExp(String.raw`import\s*\{([^}]*)\}\s*from\s*` + childModule, 'g'))) {
    for (const part of match[1].split(',').map(item => item.trim()).filter(Boolean)) {
      const [imported, local = imported] = part.split(/\s+as\s+/).map(item => item.trim());
      if (childFunctions.includes(imported)) callees.push({ callee: local, pattern: local });
    }
  }
  for (const match of code.matchAll(new RegExp(String.raw`import\s+(?:\*\s*as\s+)?([A-Za-z_]\w*)\s+from\s*` + childModule, 'g'))) {
    for (const name of childFunctions) callees.push({ callee: `${match[1]}.${name}`, pattern: String.raw`${match[1]}\s*\.\s*${name}` });
  }
  const calls = [];
  for (const { callee, pattern } of callees) {
    for (const match of code.matchAll(new RegExp(String.raw`(?<![\w$.])` + pattern + String.raw`\s*\(`, 'g'))) {
      calls.push({ callee, args: callArguments(code, match.index + match[0].length - 1) });
    }
  }
  return calls;
}
