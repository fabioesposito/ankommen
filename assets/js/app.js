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

function speakText(text, rate = 0.95) {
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

    utterance.rate = rate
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
  const rateAttr = target.getAttribute("data-rate")
  const rate = rateAttr ? Number.parseFloat(rateAttr) : 0.95
  speakText(text, rate)
})

// STT: push-to-talk microphone for the Coach chat.
const MIC_MAX_MS = 60_000
const MIC_MIN_MS = 300

const VoiceInput = {
  mounted() {
    this.button = this.el.querySelector("[data-mic-button]")
    this.status = this.el.querySelector("[data-voice-status]")
    this.recording = false
    this.pending = false
    this.recorder = null
    this.stream = null
    this.chunks = []
    this.startedAt = 0
    this.timer = null

    const supported = !!(
      navigator.mediaDevices &&
      navigator.mediaDevices.getUserMedia &&
      typeof MediaRecorder !== "undefined"
    )

    if (!this.button || !supported) return

    this.button.hidden = false
    this.onClick = () => this.toggle()
    this.button.addEventListener("click", this.onClick)
  },

  destroyed() {
    if (this.button && this.onClick) this.button.removeEventListener("click", this.onClick)
    this.clearTimer()
    this.cleanupStream()
  },

  clearTimer() {
    if (this.timer) {
      clearTimeout(this.timer)
      this.timer = null
    }
  },

  cleanupStream() {
    if (this.stream) {
      this.stream.getTracks().forEach((track) => track.stop())
      this.stream = null
    }
  },

  setButton(label, disabled) {
    if (!this.button) return
    this.button.textContent = label
    this.button.disabled = !!disabled
  },

  setStatus(text) {
    if (this.status) this.status.textContent = text
  },

  pushVoiceError(message) {
    this.pushEvent("voice_error", {message})
  },

  resetUi() {
    this.setButton("Aufnehmen", false)
    this.setStatus("")
  },

  recorderOptions() {
    if (MediaRecorder.isTypeSupported("audio/webm;codecs=opus")) {
      return {mimeType: "audio/webm;codecs=opus"}
    }

    if (MediaRecorder.isTypeSupported("audio/ogg;codecs=opus")) {
      return {mimeType: "audio/ogg;codecs=opus"}
    }

    return {}
  },

  microphoneErrorMessage(error) {
    const name = error && error.name

    if (name === "NotAllowedError" || name === "SecurityError") {
      return "Bitte Mikrofonzugriff erlauben."
    }

    if (name === "NotFoundError" || name === "DevicesNotFoundError") {
      return "Kein Mikrofon gefunden."
    }

    return "Sprachaufnahme fehlgeschlagen."
  },

  async toggle() {
    if (this.pending) return
    if (this.recording) {
      this.stop()
      return
    }
    await this.start()
  },

  async start() {
    this.pending = true

    try {
      const stream = await navigator.mediaDevices.getUserMedia({audio: true})
      this.stream = stream

      let recorder
      try {
        recorder = new MediaRecorder(stream, this.recorderOptions())
      } catch (_error) {
        recorder = new MediaRecorder(stream)
      }

      this.recorder = recorder
      this.chunks = []
      this.startedAt = Date.now()

      recorder.ondataavailable = (event) => {
        if (event.data && event.data.size > 0) this.chunks.push(event.data)
      }
      recorder.onstop = () => this.finishRecording()
      recorder.onerror = () => {
        this.cleanupStream()
        this.recording = false
        this.pending = false
        this.resetUi()
        this.pushVoiceError("Sprachaufnahme fehlgeschlagen.")
      }

      recorder.start()
      this.recording = true
      this.setButton("Stoppen", false)
      this.setStatus("Aufnahme läuft …")
      this.clearTimer()
      this.timer = setTimeout(() => {
        if (this.recording) this.stop()
      }, MIC_MAX_MS)
    } catch (error) {
      this.cleanupStream()
      this.recording = false
      this.resetUi()
      this.pushVoiceError(this.microphoneErrorMessage(error))
    } finally {
      this.pending = false
    }
  },

  stop() {
    this.clearTimer()

    if (this.recorder && this.recorder.state !== "inactive") {
      try {
        this.recorder.stop()
      } catch (_error) {
        this.cleanupStream()
        this.recording = false
        this.resetUi()
      }
    } else {
      this.cleanupStream()
      this.recording = false
      this.resetUi()
    }
  },

  async finishRecording() {
    const duration = Date.now() - this.startedAt
    const blob = new Blob(this.chunks, {
      type: (this.recorder && this.recorder.mimeType) || "audio/webm",
    })

    this.chunks = []
    this.recorder = null
    this.recording = false
    this.cleanupStream()

    if (duration < MIC_MIN_MS || blob.size === 0) {
      this.resetUi()
      return
    }

    this.setButton("Wird transkribiert …", true)
    this.setStatus("Wird transkribiert …")

    try {
      const form = new FormData()
      form.append("audio", blob, "recording.webm")

      const response = await fetch("/api/transcribe", {
        method: "POST",
        headers: {"x-csrf-token": csrfToken},
        body: form,
      })

      let data = null
      try {
        data = await response.json()
      } catch (_error) {
        data = null
      }

      if (response.ok && data && typeof data.text === "string" && data.text.trim() !== "") {
        this.pushEvent("transcript", {text: data.text}, () => {
          const textarea = this.el.querySelector("textarea")

          if (textarea) {
            textarea.focus()
            const length = textarea.value.length
            textarea.setSelectionRange(length, length)
          }
        })
      } else {
        this.pushVoiceError(
          (data && data.error) || "Sprachaufnahme konnte nicht verarbeitet werden."
        )
      }
    } catch (_error) {
      this.pushVoiceError("Sprachaufnahme konnte nicht verarbeitet werden.")
    } finally {
      this.resetUi()
    }
  },
}

const StudyKeys = {
  mounted() {
    this.onKey = (event) => {
      const target = event.target instanceof Element ? event.target : null

      if (
        target &&
        (target.closest("input, textarea, select, button, a, [contenteditable]") ||
          target.isContentEditable)
      ) {
        return
      }

      if (event.ctrlKey || event.metaKey || event.altKey) return

      if ([" ", "Enter", "1", "2", "3", "4"].includes(event.key)) {
        event.preventDefault()
      }

      this.pushEvent("handle_key", {key: event.key})
    }

    window.addEventListener("keydown", this.onKey)
  },

  destroyed() {
    window.removeEventListener("keydown", this.onKey)
  },
}

const AutoplaySpeech = {
  mounted() {
    this.maybeSpeak()
  },

  updated() {
    this.maybeSpeak()
  },

  maybeSpeak() {
    const cardId = this.el.getAttribute("data-card-id")
    if (cardId === this.lastCardId) return
    this.lastCardId = cardId

    if (!speechSupported) {
      // No browser TTS: reveal the sentence and rating buttons instead of dead-ending.
      this.pushEvent("reveal", {})
      return
    }

    const text = this.el.getAttribute("data-autoplay")
    if (text) speakText(text)
  },
}

const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {VoiceInput, StudyKeys, AutoplaySpeech},
})

liveSocket.connect()
window.liveSocket = liveSocket
