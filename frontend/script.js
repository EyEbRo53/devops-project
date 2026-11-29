const form = document.getElementById("shorten-form");
const urlInput = document.getElementById("url-input");
const shortenButton = document.getElementById("shorten-button");
const errorMessage = document.getElementById("error-message");
const result = document.getElementById("result");
const shortUrlInput = document.getElementById("short-url");
const copyButton = document.getElementById("copy-button");

function showError(message) {
  errorMessage.textContent = message;
  errorMessage.hidden = false;
  result.hidden = true;
}

function showResult(shortUrl) {
  shortUrlInput.value = shortUrl;
  copyButton.textContent = "Copy";
  result.hidden = false;
  errorMessage.hidden = true;
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  shortenButton.disabled = true;

  try {
    // Relative URL so it works locally and behind the load balancer.
    const response = await fetch("/api/shorten", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ url: urlInput.value.trim() }),
    });
    const data = await response.json();

    if (response.ok) {
      showResult(data.shortUrl);
    } else {
      showError(data.error || "Something went wrong. Please try again.");
    }
  } catch (error) {
    console.error(error);
    showError("Could not reach the server. Please try again.");
  } finally {
    shortenButton.disabled = false;
  }
});

copyButton.addEventListener("click", async () => {
  // The Clipboard API only works on HTTPS or localhost, so fall back to
  // the older copy command when it is missing or blocked.
  try {
    await navigator.clipboard.writeText(shortUrlInput.value);
  } catch {
    shortUrlInput.select();
    document.execCommand("copy");
  }
  copyButton.textContent = "Copied!";
});
