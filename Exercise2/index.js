function greet(name) {
  return `Hello, ${name}! Welcome to m324-app.`;
}

function add(a, b) {
  return a + b;
}

function main() {
  console.log(greet("GIBZ"));
  console.log(`2 + 3 = ${add(2, 3)}`);

  // Task 5.2: keep the process alive so the container keeps running
  // (and node --watch can restart it after a code change).
  const timer = setInterval(() => {
    console.log(`[${new Date().toISOString()}] m324-app is running`);
  }, 5000);

  // Stop cleanly on Ctrl+C / docker stop (node runs as PID 1 in the container).
  const stop = () => {
    clearInterval(timer);
    process.exit(0);
  };
  process.on("SIGINT", stop);
  process.on("SIGTERM", stop);
}

if (require.main === module) {
  main();
}

module.exports = { greet, add };
