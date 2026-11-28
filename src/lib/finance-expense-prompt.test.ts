import assert from "node:assert/strict";

import { buildFinanceExpenseFollowupSystemPrompt, buildFinanceExpenseSystemPrompt } from "./finance-expense-prompt";

const prompt = buildFinanceExpenseSystemPrompt(null);

assert.match(prompt, /到手工资 200,000 元/);
assert.match(prompt, /住房公积金 36,000 元/);
assert.match(prompt, /到手医保 4,000 元/);
assert.match(prompt, /住房公积金不计入流动现金/);
assert.match(prompt, /用户明确提供的是年薪口径/);
assert.match(prompt, /跨年度累计消费直接与一年的工资比较/);
assert.match(prompt, /已有消费是否存在浪费风险/);

const followupPrompt = buildFinanceExpenseFollowupSystemPrompt();
assert.match(followupPrompt, /只根据已经提供的对话上下文/);
assert.doesNotMatch(followupPrompt, /read_large_expenses/);

console.log("finance expense salary prompt test passed");
