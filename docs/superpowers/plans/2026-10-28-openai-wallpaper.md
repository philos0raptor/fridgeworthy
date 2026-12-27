# OpenAI Wallpaper Integration Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Generate a styled wallpaper from the selected period's actual artwork images through OpenAI and display the stored result in Fridgeworthy.

**Architecture:** Keep the iOS `generate-wallpaper` and `check-wallpaper` contract. The generate function validates ownership, snapshots the artwork set, and starts a background task. That task sends the prepared artwork images to OpenAI Image Edits, saves the result in Supabase Storage, and updates the wallpaper row; check reads the row status.

**Tech Stack:** Supabase Edge Functions (Deno), OpenAI Image Edits API, Postgres, SwiftUI.

**Spec:** `docs/superpowers/specs/2026-10-26-hand-up-art-design.md` plus the approved October 27–28 discussion: use the ChatGPT-style image result, preserve recognizable child marks, and keep original and styled choices.

## Global Constraints

- Keep OpenAI credentials on the server.
- Preserve child ownership checks and the exact selected date range.
- Leave the untouched source artwork in the private bucket.
- Avoid duplicate charged jobs for an identical child, period, and style request.

## Review Focus

- Missing or invalid dates, empty periods, foreign children, missing image bytes, OpenAI errors, duplicate requests, and partial storage failures.

## Tasks

### 1. Pure generation helpers and tests

- [x] Add deterministic artwork selection and a faithful prompt helper.
- [x] Test period selection, image count cap, and no invented text instruction.

### 2. Server generation and status

- [x] Replace fal submission with an authenticated OpenAI Image Edits background task.
- [x] Save output bytes and row status; make check-wallpaper read that status without fal.
- [x] Verify source syntax and backend contract tests.

### 3. Client and operator setup

- [x] Update stale fal comments and user copy.
- [x] Document secret, deployment, and smoke-test steps without writing credentials to the repository.
- [x] Build the iOS app and review the final diff.

Deployment and a live OpenAI smoke test await reactivation and access to the app's Supabase project, plus its `OPENAI_API_KEY` Edge Function secret.
