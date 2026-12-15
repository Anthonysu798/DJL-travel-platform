// A small YAML reader for the repository's own compose and GitHub workflow files, so the static infra checks need no
// dependency. It covers what those files use: block mappings and sequences (including sequences of mappings),
// literal block scalars (|, |-), flow sequences ([a, b] or JSON), plain, single- and double-quoted scalars, full-line
// and trailing comments, anchors (&name), aliases (*name) and merge keys (<<: *name). Anything else throws, so a
// construct the checks do not understand fails loudly instead of being misread. Scalars stay strings (or null).

const isSkippable = text => text.trim() === '' || text.trim().startsWith('#');
const indentOf = text => text.length - text.trimStart().length;

// Removes a trailing " # comment" that is outside quotes.
function stripComment(text) {
  let quote = null;
  for (let index = 0; index < text.length; index++) {
    const char = text[index];
    if (quote) {
      if (char === quote) quote = null;
    } else if (char === '"' || char === "'") {
      if (index === 0 || /\s|\[|,/.test(text[index - 1])) quote = char;
    } else if (char === '#' && (index === 0 || /\s/.test(text[index - 1]))) {
      return text.slice(0, index).trimEnd();
    }
  }
  return text.trimEnd();
}

function scalar(raw) {
  const text = stripComment(raw).trim();
  if (text === '' || text === '~' || text === 'null') return null;
  if (text.startsWith('"')) return JSON.parse(text);
  if (text.startsWith("'")) {
    if (!text.endsWith("'")) throw new SyntaxError('Unterminated single-quoted scalar: ' + text);
    return text.slice(1, -1).replace(/''/g, "'");
  }
  if (text.startsWith('{')) throw new SyntaxError('Flow mappings are not supported: ' + text);
  return text;
}

function flowSequence(raw) {
  const text = stripComment(raw).trim();
  if (!text.endsWith(']')) throw new SyntaxError('Unterminated flow sequence: ' + text);
  try {
    return JSON.parse(text);
  } catch {
    const inner = text.slice(1, -1).trim();
    return inner === '' ? [] : inner.split(',').map(item => scalar(item));
  }
}

const mappingLine = /^(<<|[A-Za-z0-9_.$/-]+|"[^"]+"|'[^']+'):(?:\s+(.*))?$/;

export function parseYaml(source) {
  const lines = source.replace(/\t/g, '    ').split('\n');
  const anchors = new Map();

  const next = from => {
    let index = from;
    while (index < lines.length && isSkippable(lines[index])) index++;
    return index;
  };

  function blockScalar(start, parentIndent, chomp) {
    const collected = [];
    let index = start;
    let contentIndent = null;
    while (index < lines.length) {
      const line = lines[index];
      if (line.trim() === '') { collected.push(''); index++; continue; }
      const indent = indentOf(line);
      if (indent <= parentIndent) break;
      contentIndent ??= indent;
      collected.push(line.slice(contentIndent));
      index++;
    }
    while (collected.length && collected.at(-1) === '') collected.pop();
    return [collected.join('\n') + (chomp === '-' ? '' : '\n'), index];
  }

  // The value written after "key:" (or after "- "), which may continue on deeper lines.
  function valueAfter(rest, index, indent) {
    let text = rest ?? '';
    let anchor = null;
    const anchored = /^&([A-Za-z0-9_-]+)\s*(.*)$/.exec(text);
    if (anchored) { anchor = anchored[1]; text = anchored[2]; }
    let value;
    let after = index + 1;
    const body = stripComment(text).trim();
    if (body === '') {
      const following = next(index + 1);
      if (following < lines.length && indentOf(lines[following]) > indent) [value, after] = block(following, indentOf(lines[following]));
      else if (following < lines.length && indentOf(lines[following]) === indent && lines[following].trim().startsWith('- ')) {
        // A sequence may sit at the same indent as its key.
        [value, after] = block(following, indent);
      } else value = null;
    } else if (body === '|' || body === '|-') {
      [value, after] = blockScalar(index + 1, indent, body.slice(1));
    } else if (body.startsWith('*')) {
      if (!anchors.has(body.slice(1))) throw new SyntaxError('Unknown alias ' + body);
      value = anchors.get(body.slice(1));
    } else if (body.startsWith('[')) {
      value = flowSequence(body);
    } else {
      value = scalar(text);
    }
    if (anchor) anchors.set(anchor, value);
    return [value, after];
  }

  function mapping(start, indent) {
    const result = {};
    let index = start;
    while (index < lines.length) {
      index = next(index);
      if (index >= lines.length) break;
      const line = lines[index];
      const lineIndent = indentOf(line);
      if (lineIndent < indent) break;
      if (lineIndent > indent) throw new SyntaxError(`Unexpected indentation at line ${index + 1}: ${line.trim()}`);
      const text = line.trim();
      if (text.startsWith('- ') || text === '-') break;
      const match = mappingLine.exec(text);
      if (!match) throw new SyntaxError(`Unsupported line ${index + 1}: ${text}`);
      const key = /^["']/.test(match[1]) ? scalar(match[1]) : match[1];
      const [value, after] = valueAfter(match[2], index, indent);
      if (key === '<<') {
        if (!value || typeof value !== 'object' || Array.isArray(value)) throw new SyntaxError('A merge key needs a mapping alias');
        for (const [name, merged] of Object.entries(value)) if (!Object.hasOwn(result, name)) result[name] = merged;
      } else {
        result[key] = value;
      }
      index = after;
    }
    return [result, index];
  }

  function sequence(start, indent) {
    const result = [];
    let index = start;
    while (index < lines.length) {
      index = next(index);
      if (index >= lines.length) break;
      const line = lines[index];
      if (indentOf(line) !== indent || !(line.trim().startsWith('- ') || line.trim() === '-')) break;
      const item = line.trim().slice(1).trimStart();
      const itemIndent = indent + (line.trim().length - item.length);
      if (mappingLine.test(item)) {
        // A mapping item: its first key sits on the dash line, the rest at the same column below.
        lines[index] = ' '.repeat(itemIndent) + item;
        const [value, after] = mapping(index, itemIndent);
        result.push(value);
        index = after;
      } else {
        const [value, after] = valueAfter(item, index, indent);
        result.push(value);
        index = after;
      }
    }
    return [result, index];
  }

  function block(start, indent) {
    const text = lines[start].trim();
    return text.startsWith('- ') || text === '-' ? sequence(start, indent) : mapping(start, indent);
  }

  const first = next(0);
  if (first >= lines.length) return null;
  const [document, end] = block(first, indentOf(lines[first]));
  if (next(end) < lines.length) throw new SyntaxError(`Unparsed content at line ${next(end) + 1}: ${lines[next(end)].trim()}`);
  return document;
}
