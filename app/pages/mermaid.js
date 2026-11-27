import { escape } from './utils';

const MERMAID_FIRST_LINE_RE = /^(?:gantt|sequenceDiagram|erDiagram|journey|pie|mindmap|timeline|gitGraph|quadrantChart|requirementDiagram|sankey-beta|xychart-beta|block-beta|packet-beta|kanban|architecture-beta|classDiagram(?:-v2)?|stateDiagram(?:-v2)?|C4(?:Context|Container|Component|Dynamic|Deployment)|(?:graph|flowchart)\s+(?:TB|BT|RL|LR|TD);?)$/;

const mermaidChart = (code) => {
  return `<div class="mermaid">${escape(code)}</div>`;
};

const MermaidPlugin = (md) => {
  const origin = md.renderer.rules.fence.bind(md.renderer.rules);
  md.renderer.rules.fence = (tokens, idx, options, env, slf) => {
    const token = tokens[idx];
    const code = token.content.trim();
    if (typeof token.info === 'string' && token.info.trim() === 'mermaid') {
      return mermaidChart(code);
    }
    const firstLine = code.split(/\n/)[0].trim();
    if (MERMAID_FIRST_LINE_RE.test(firstLine)) {
      return mermaidChart(code);
    }
    return origin(tokens, idx, options, env, slf);
  };
};

export default MermaidPlugin;
