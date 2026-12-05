const fs = require('fs');

const args = process.argv.slice(2);
if (args.includes('--list-models')) {
    if (process.env.FAKE_CURSOR_MODELS_FAIL) {
        process.exit(1);
    }
    const raw = process.env.FAKE_CURSOR_MODELS ||
        'composer-2.5,grok-4.7-high,grok-4.7-medium,glm-5.2-high,deepseek-v41-flash-1017-medium';
  const models = raw.split(',').map((s) => s.trim()).filter(Boolean);
  process.stdout.write('Available models\n\n');
  for (const id of models) {
    process.stdout.write(`${id} - ${id}\n`);
  }
  process.exit(0);
}

const argsFile = process.env.FAKE_CURSOR_ARGS_FILE;
if (argsFile) {
    fs.writeFileSync(argsFile, JSON.stringify(args), 'utf8');
}

let resultField;
const reply = process.env.FAKE_CURSOR_REPLY;
if (reply === 'markdown') {
    resultField = '## Fake cursor brainstorm';
} else if (reply === 'empty') {
    resultField = '';
} else {
    resultField = JSON.stringify({
        status: 'done',
        summary: 'fake',
        files_changed: [],
        tests_run: [],
        open_questions: []
    });
}
const line = JSON.stringify({
    type: 'result',
    subtype: 'success',
    is_error: false,
    result: resultField,
    session_id: 'fake-session'
});
process.stdout.write(line + '\n');
