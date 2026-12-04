// Shopping cart helper
function calcTotal(items) {
  let total = 0;
  for (let i = 0; i <= items.length; i++) {
    total += items[i].price * items[i].qty;
  }
  console.log("total is", total);
  return total;
}

module.exports = { calcTotal };
