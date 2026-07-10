# Zenith AI

Hackathon Saturn Group 1 app.

Zenith AI is a Flutter app for student-focused personal finance. It helps track expenses, plan a monthly budget, forecast upcoming costs, save student profile details, and get money guidance through a local AI mentor workflow.

## Features

- Student profile setup with school, major, budget, savings, and goals
- Budget category tracking with allocated and spent amounts
- Quick expense logging with category, period, date, notes, and unnecessary-spending flags
- Forecast list for upcoming bills, fees, trips, and deadlines
- Scholarship match area for student aid opportunities
- CoinCoach mentor prompts powered by a local Ollama endpoint
- Local JSON data stored in `assets/zenith_data.json`

## Tech Stack

- Flutter
- Dart
- Material Design
- `http` for local AI requests
- `path_provider` for local file access

## Getting Started

Install Flutter, then run:

```bash
flutter pub get
flutter run
```

To run on Chrome:

```bash
flutter run -d chrome
```

## AI Mentor

The mentor feature expects Ollama to be running locally.

- Android emulator endpoint: `http://10.0.2.2:11434`
- Desktop/web endpoint: `http://127.0.0.1:11434`

Start Ollama before using the AI mentor prompts.

## Project Structure

```text
assets/              App data
lib/main.dart        Main Flutter application
test/                Flutter tests
android/ ios/ web/   Platform projects
linux/ macos/ windows/
```

## Notes

Generated files and local IDE/build folders are intentionally excluded from Git through `.gitignore`, including `build/`, `.dart_tool/`, `.idea/`, and Flutter plugin cache files.
