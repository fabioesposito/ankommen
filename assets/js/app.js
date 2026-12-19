// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")

// TTS: browser speech synthesis with a German voice.
const speechSupported = "speechSynthesis" in window

if (!speechSupported) {
  document.documentElement.classList.add("no-speech")
}

function pickGermanVoice() {
  if (!speechSupported) return null

  const voices = window.speechSynthesis.getVoices() || []
  const german = voices.filter((voice) => /^de([-_]|$)/i.test(voice.lang || ""))

  return (
    german.find((voice) => /^de[-_]DE/i.test(voice.lang) && /anna/i.test(voice.name)) ||
    german.find((voice) => /^de[-_]DE/i.test(voice.lang)) ||
    german[0] ||
    null
  )
}

function speakText(text) {
  if (!speechSupported || !text) return

  try {
    window.speechSynthesis.cancel()
    const utterance = new SpeechSynthesisUtterance(text)
    const voice = pickGermanVoice()

    if (voice) {
      utterance.voice = voice
      utterance.lang = voice.lang
    } else {
      utterance.lang = "de-DE"
    }

    utterance.rate = 0.95
    window.speechSynthesis.speak(utterance)
  } catch (_error) {
    // Speech synthesis is best effort; ignore browser voice errors.
  }
}

document.addEventListener("click", (event) => {
  const target = event.target instanceof Element ? event.target.closest("[data-speak]") : null
  if (!target) return

  const text = target.getAttribute("data-speak")
  if (!text) return

  event.preventDefault()
  speakText(text)
})

const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
})

liveSocket.connect()
window.liveSocket = liveSocket
