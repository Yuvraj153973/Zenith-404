# Zenith AI

[!NOTE]
AI-Generated Project: This project was developed entirely using AI tools as part of a school hackathon requirement. The application was generated with the assistance of OpenAI Codex and GitHub Copilot, which were used for code generation, implementation, and development. This was an intentional part of the hackathon's requirements and objectives.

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

## Download and Setup

### Option 1: Clone with Git

```bash
git clone https://github.com/Yuvraj153973/Zenith-404.git
cd Zenith-404
```

### Option 2: Download ZIP

1. Open the GitHub repository.
2. Click **Code**.
3. Click **Download ZIP**.
4. Extract the ZIP file.
5. Open the extracted folder in VS Code or Android Studio.

### Install Requirements

Before running the app, install:

- Flutter SDK
- Android Studio
- Android SDK and Android SDK Platform Tools
- A code editor such as VS Code or Android Studio
- Ollama and the model Qwen 2.5 model downloaded using it

  **Note** - You need to have Ollama open while running the app if you wish to use the on device AI. The on-device AI does not work on android emulator or an android device 

Check that Flutter is installed correctly:

```bash
flutter doctor
```

If Flutter reports Android setup issues, open Android Studio and install the missing Android SDK components from **Settings > Languages & Frameworks > Android SDK**.

Install the app dependencies:

```bash
flutter pub get
```

## Run on an Android Device

### 1. Enable Developer Options

On your Android phone:

1. Open **Settings**.
2. Go to **About phone**.
3. Tap **Build number** 7 times to enable Developer Options.
4. Go back to **Settings** and open **Developer options**.
5. Turn on **USB debugging**.

### 2. Connect the Phone

1. Connect your Android phone to your computer with a USB cable.
2. On the phone, allow the USB debugging permission when prompted.
3. Check that Flutter detects the device:

```bash
flutter devices
```

Your phone should appear in the device list.

### 3. Run the App

From the project folder, run:

```bash
flutter run
```

If multiple devices are connected, choose the Android device ID from:

```bash
flutter devices
```

Then run:

```bash
flutter run -d DEVICE_ID
```

Replace `DEVICE_ID` with the device ID shown by Flutter.

### Build an APK

To create an Android APK that can be installed manually:

```bash
flutter build apk
```

The APK will be created at:

```text
build/app/outputs/flutter-apk/app-release.apk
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
