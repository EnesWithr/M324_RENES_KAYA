const test = require("node:test");
const assert = require("node:assert/strict");
const { greet, add } = require("./index.js");

test("greet returns a greeting with the name", () => {
  assert.equal(greet("GIBZ"), "Hello, GIBZ! Welcome to m324-app.");
});

test("add sums two numbers", () => {
  assert.equal(add(2, 3), 6);
});
