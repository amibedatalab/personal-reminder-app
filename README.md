# Roomi

## Project layout

| Directory | Responsibility |
|---|---|
| `lib/features/` | Authentication, home, schedule, finance and voice screens |
| `lib/core/` | Android platform channel and app theme |
| `lib/shared/widgets/` | Reusable task editor |
| `lib/utils/` | Command parsing and time normalization |
| `static/media/` | Screenshots and preview images |
| `android/app/src/main/` | Native Android features, packaged models and resources |
| `backend/` | [Optional JWT account API and local setup](backend/README.md) |
| `test/` | Flutter tests |

The mobile app still uses the offline demo session. The account service runs separately.

## Overview
Roomi is a privacy-first, AI-powered personal assistant built with Flutter. It supports multilingual voice commands, spoken reminders, TODOs, smart scheduling, and on-device screenshot and PDF understanding, all without requiring an internet connection.
