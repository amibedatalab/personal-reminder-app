# Roomi

## Run the API with Docker

After configuring the backend secrets, run `docker compose up --build -d --wait` from the repository root. See [Docker setup and cloud deployment](backend/README.md#docker) for required configuration, migrations and testing.

## Project layout

| Directory | Responsibility |
|---|---|
| `lib/features/` | Authentication, home, schedule, finance and voice screens |
| `lib/core/` | Android platform channel and app theme |
| `lib/shared/widgets/` | Reusable task editor |
| `lib/utils/` | Command parsing and time normalization |
| `static/media/` | Screenshots and preview images |
| `android/app/src/main/` | Native Android features, packaged models and resources |
| `backend/` | [JWT account API and local setup](backend/README.md) |
| `test/` | Flutter tests |

Sign up with a full name, email and password. See [backend setup and phone testing](backend/README.md). Only FastAPI talks to PostgreSQL.

## Overview
Roomi is a privacy-first, AI-powered personal assistant built with Flutter. It supports multilingual voice commands, spoken reminders, TODOs, smart scheduling, and on-device screenshot and PDF understanding. Authentication requires the API. Reminders, TODOs, OCR and speech processing remain local.

## Subscription reminders

In Smart Schedule, import a screenshot or PDF showing a subscription table. Roomi uses the positions of labels and dates on the page to suggest individual reminders. Check the product names and billing dates before approving. Use the group button for a shared reminder time or choose a time and edit each name separately. The default is 9 AM on each listed date.

Roomi keeps proposed names in memory until review. Approved names are stored locally and may be spoken aloud. No subscription names, images or billing dates are sent to the account API. Unclear layouts can require manual entry. Each approval creates a one-time reminder because the billing interval may be unknown.
