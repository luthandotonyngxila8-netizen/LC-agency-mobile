# 🎙️ Sales Call Recorder

A real-time call recording and transcription web app for sales professionals. Record your sales calls, get live transcripts, and export everything as text or audio files.

## Features

✅ **Real-Time Audio Recording** — Captures high-quality audio from your microphone
✅ **Live Transcription** — Uses Web Speech API for real-time speech-to-text conversion
✅ **Audio Visualization** — Visual feedback showing audio levels during recording
✅ **Call Information** — Track client name, call type, and notes for each recording
✅ **Live Statistics** — Word count and character count update as you record
✅ **Export Options** — Download transcripts as text files and audio as WAV files
✅ **Dark Mode Support** — Automatically adapts to your system theme
✅ **Responsive Design** — Works on desktop and tablet
✅ **No Backend Required** — Everything runs locally in your browser

## How to Use

### Quick Start

1. Open `call-recorder.html` in your web browser
2. Enter the **Client Name** (e.g., "Wonga Technologies")
3. Select the **Call Type** (Discovery, Proposal, Follow-up, etc.)
4. Optionally add **Notes** for context
5. Click **"Start Recording"**
6. Your microphone will activate and recording begins immediately
7. The transcript appears in real-time on the right panel
8. Click **"Stop Recording"** when done
9. Copy, export, or download your transcript and audio

### Recording Screen

- **Timer** — Shows elapsed time (updates every 100ms)
- **Audio Visualizer** — Visual representation of audio levels
- **Start/Stop Buttons** — Control recording state
- **Recording Indicator** — Shows when recording is active
- **Live Transcript** — Real-time transcription as you speak

### Export Options

1. **Copy Transcript** — Copies all text to your clipboard
2. **Export as Text** — Downloads a formatted text file with metadata
3. **Download Audio** — Saves the recording as a WAV file

Exported files are automatically named with the client name and date:
- Transcript: `ClientName-2026-08-25-transcript.txt`
- Audio: `ClientName-2026-08-25-recording.wav`

## Technical Details

### Speech Recognition

- Uses the **Web Speech API** (built into modern browsers)
- Supports continuous recognition with interim results
- Supports 100+ languages (currently set to English US)
- Automatically handles pauses and silence

### Audio Recording

- Records using the **MediaRecorder API**
- Captures at the system's default sample rate
- Applies echo cancellation, noise suppression, and auto-gain control
- Exports as WAV format (compatible with all media players)

### Browser Support

| Feature | Chrome | Firefox | Safari | Edge |
|---------|--------|---------|--------|------|
| Audio Recording | ✅ | ✅ | ✅ | ✅ |
| Speech Recognition | ✅ | ✅ | ⚠️ | ✅ |
| Download | ✅ | ✅ | ✅ | ✅ |

⚠️ Safari's Web Speech API support is limited; consider using Chrome or Firefox for best results.

## Privacy & Security

- **No Cloud Required** — All recording and transcription happens locally in your browser
- **No Data Storage** — Recordings are never uploaded unless you explicitly export them
- **Microphone Permission** — You grant permission when starting recording
- **HTTPS Recommended** — For production use, serve over HTTPS (browsers may block microphone access over HTTP)

## Advanced Usage

### Keyboard Shortcuts

- Press **Enter** or click "Start Recording" to begin
- Press **Escape** or click "Stop Recording" to end

### Call Types

- **Discovery Call** — Initial exploration of client needs
- **Proposal Call** — Presenting a solution
- **Follow-up Call** — Checking in on proposal
- **Negotiation Call** — Working through terms
- **Closing Call** — Finalizing the deal
- **Other** — Any other type of call

### Tips for Best Results

1. **Microphone Setup** — Use a headset or external microphone for better quality
2. **Quiet Environment** — Record in a quiet room to reduce background noise
3. **Direct Speech** — Speak clearly and directly into the microphone
4. **Pause for Clarity** — Natural pauses help the transcription break sentences
5. **Double-Check Export** — Review your exported text for accuracy (may need minor corrections)

## Limitations & Known Issues

### Web Speech API Limitations

1. **Accuracy** — May not be 100% accurate (typically 85-95% for clear speech)
2. **Language Detection** — Currently set to English US; switching languages requires code modification
3. **Technical Terms** — May struggle with industry-specific jargon (proper names, product names)
4. **Requires Internet** — Web Speech API needs internet connection (though local recording still works)

### Browser-Specific Issues

- **Firefox** — May have shorter timeout windows; reload if recognition stops
- **Safari** — Limited or no Web Speech API support; consider Chrome/Firefox alternative

## Future Enhancements

Potential features to add:

- 🔄 Integration with Google Drive / Dropbox for cloud backup
- 🤖 Premium transcription (Deepgram, AssemblyAI) for higher accuracy
- 🌍 Multi-language support with automatic language detection
- 👥 Speaker identification (distinguish between client and you)
- 📊 Call summary and key points extraction
- 🔍 Searchable transcript index
- 📧 Automatic email delivery of recordings and transcripts
- 🔐 Password protection for sensitive recordings
- ⏪ Playback with transcript synchronization

## Troubleshooting

### Microphone Not Working
- Check browser permissions for microphone access
- Ensure no other app is using the microphone
- Try a different browser
- Restart your computer

### No Transcription Appearing
- Make sure you're using Chrome, Edge, or Firefox
- Check your internet connection (Web Speech API requires it)
- Try speaking louder and more clearly
- Check browser console for errors (F12)

### Audio Quality Issues
- Use a better quality microphone
- Record in a quieter environment
- Check your system volume isn't too loud (causes clipping)
- Try different audio input devices in system settings

### Export Not Working
- Check browser's download settings
- Ensure you have write permissions to your Downloads folder
- Try a different browser if it still fails

## Browser Console Debugging

Open your browser's developer console (F12) to see:
- Speech recognition start/stop events
- Any errors or warnings
- Audio context information

## Support & Feedback

For issues, feature requests, or improvements:
1. Check the troubleshooting section above
2. Clear browser cache and reload
3. Try in a different browser
4. Check browser console for errors

## License

This call recorder is built for sales professionals and is provided as-is for personal and business use.

---

**Happy recording!** 🎙️ Remember to always get consent from all parties before recording calls.
