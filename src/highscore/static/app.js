const tap = document.querySelector("#tap");
const statusLine = document.querySelector("#status");
const form = document.querySelector("#save");
let score = 0;
let running = false;

async function showScores() {
  const response = await fetch("api/scores");
  if (!response.ok) throw new Error(response.status);
  document.querySelector("#scores").replaceChildren(
    ...(await response.json()).map(({ name, score }) => {
      const row = document.createElement("tr");
      for (const value of [name, score]) row.insertCell().textContent = value;
      return row;
    }),
  );
}

tap.addEventListener("click", () => {
  if (!running) {
    running = true;
    score = 0;
    form.hidden = true;
    tap.textContent = "Click!";
    statusLine.textContent = "Score: 0";
    setTimeout(() => {
      running = false;
      tap.disabled = true;
      statusLine.textContent = `Time! You scored ${score}.`;
      form.hidden = false;
      // Short pause so stray clicks don't start a new round.
      setTimeout(() => { tap.disabled = false; tap.textContent = "Play again"; }, 1000);
    }, 10000);
    return;
  }
  statusLine.textContent = `Score: ${++score}`;
});

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const response = await fetch("api/scores", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ name: document.querySelector("#name").value, score }),
  });
  if (!response.ok) {
    statusLine.textContent = "Could not save that score.";
    return;
  }
  form.hidden = true;
  await showScores();
});

showScores().catch(() => { statusLine.textContent = "Could not load high scores."; });
