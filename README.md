# TaDa ⚡

> **Minimalist, ultra-fast, cross-platform task scratchpad for developers & AI coding pairs.**

TaDa is designed to serve as a lightweight, zero-friction temporary scratchpad for capturing and tracking quick tasks and ideas while working alongside an AI coding assistant. It prioritizes **zero cognitive load**, **single-action interactions**, and **instant phone-to-PC sync** via Supabase Realtime.

---

## ✨ Features & Design Philosophy

- **Linear / Raycast Monochrome Aesthetic**: 1px subtle borders, 0 elevation shadows, generous padding, and crisp typography using Inter and JetBrains Mono.
- **Zero Friction**: No due dates, priority tags, complex descriptions, or confirmation dialogs. Every action (capture, advance stage, finish, delete) takes a single tap, swipe, or keypress.
- **Adaptive Layout**:
  - **Desktop / Web**: 4-column kanban board split view (`Idea`, `Working On`, `Done`, `Tested`) with auto-focused quick-add input for rapid-fire `Enter ↵` entries.
  - **Mobile (iOS & Android)**: Adaptive 4-tab interface with touch gestures (swipe right to advance stage, swipe left to delete).
- **Optimistic UI**: Local state updates immediately before awaiting network response, ensuring the UI remains ultra-responsive under any network conditions.
- **Instant Phone-to-PC Sync**: Powered by `supabase_flutter` with Realtime publications enabled.
- **Optional Supabase User Authentication**: Non-intrusive auth system. Users can use the scratchpad immediately as guests without forced logins. A profile icon on the home page allows signing up, signing in, password reset, or account management at any time.

---

## 🏗️ Architecture & Folder Structure

```
lib/
├── constants/
│   ├── app_icons.dart            # Sharp, minimalist Material icons
│   └── supabase_config.dart      # Supabase URL & Key constants
├── models/
│   ├── project.dart              # Project model (id, name, createdAt, count)
│   └── task_item.dart            # TaskItem model & TaskStatus transitions
├── screens/
│   ├── dashboard_screen.dart     # Responsive project folder grid, sync indicator & Profile icon
│   └── project_workspace_screen.dart # 4-column desktop split view & mobile tabs
├── services/
│   └── supabase_service.dart     # Supabase Auth, Realtime streams & local fallback
├── widgets/
│   ├── auth_dialog.dart          # Sign In / Sign Up modal & Account Profile sheet
│   ├── new_project_card.dart     # Inline Enter-to-create project card
│   └── task_tile.dart            # Single-action advance, finish, and delete tile
└── main.dart                     # Edge-to-edge entry point & monochrome ThemeData
```

---

## 🗄️ Supabase Setup & SQL Migration

Run the provided SQL script in your **Supabase Project -> SQL Editor**:

```sql
-- 1. Enable UUID Extension
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 2. Projects Table
CREATE TABLE IF NOT EXISTS public.projects (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 3. Tasks Table
CREATE TABLE IF NOT EXISTS public.tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'idea' CHECK (status IN ('idea', 'working_on', 'done', 'tested')),
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 4. Indices
CREATE INDEX IF NOT EXISTS idx_tasks_project_id ON public.tasks(project_id);
CREATE INDEX IF NOT EXISTS idx_tasks_status ON public.tasks(status);
CREATE INDEX IF NOT EXISTS idx_tasks_created_at ON public.tasks(created_at ASC);
CREATE INDEX IF NOT EXISTS idx_projects_created_at ON public.projects(created_at DESC);

-- 5. Row Level Security (Permissive for personal scratchpad use)
ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Allow public full access to projects"
ON public.projects FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

CREATE POLICY "Allow public full access to tasks"
ON public.tasks FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

-- 6. Enable Supabase Realtime Replication
ALTER PUBLICATION supabase_realtime ADD TABLE public.projects;
ALTER PUBLICATION supabase_realtime ADD TABLE public.tasks;

ALTER TABLE public.projects REPLICA IDENTITY FULL;
ALTER TABLE public.tasks REPLICA IDENTITY FULL;
```

*(This migration is also saved directly in [`supabase/schema.sql`](supabase/schema.sql)).*

---

## 🚀 Running the App

### 1. Configure Supabase (.env)
Copy `.env.example` to `.env` (which is gitignored to protect your credentials):
```bash
cp .env.example .env
```
Inside `.env`, fill in your project credentials:
```env
SUPABASE_URL=https://your-project-id.supabase.co
SUPABASE_ANON_KEY=your-anon-key-here
```

### 2. Launch
```bash
flutter run
```

*(You can also pass credentials via `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` or use the in-app connection modal from the dashboard).*

### Target Specific Platforms:
- **Windows**: `flutter run -d windows`
- **macOS**: `flutter run -d macos`
- **Web**: `flutter run -d chrome`
- **Android**: `flutter run -d android`
- **iOS**: `flutter run -d ios`

---

## 🧪 Testing

Run unit and widget tests:
```bash
flutter test
```
