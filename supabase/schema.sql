-- ==============================================================================
-- TaDa: Ultra-Fast Minimalist Task Scratchpad Database Schema & Migrations
-- ==============================================================================
-- Run this script directly in the Supabase SQL Editor.
-- It is 100% idempotent (safe to run on fresh databases or existing ones).
-- It configures:
--   1. Extensions (pgcrypto)
--   2. Projects table + all columns (user_id, is_bookmarked, updated_at, deleted_at)
--   3. Tasks table + all columns (project_id, content, status, user_id, deleted_at)
--   4. Status CHECK constraint matching TaDa's 4-tier pipeline (idea, working_on, done, tested)
--   5. High-performance composite & partial indexes
--   6. Strict Row Level Security (RLS) policies for user data isolation
--   7. Automated updated_at and soft-delete synchronization triggers
--   8. Realtime replication publication & FULL replica identity
--   9. Recycle Bin 30-day automated cleanup function & cron schedule
-- ==============================================================================

-- 1. Enable UUID Extension
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 2. Projects Table
CREATE TABLE IF NOT EXISTS public.projects (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    user_id UUID DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
    is_bookmarked BOOLEAN DEFAULT false NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
    deleted_at TIMESTAMPTZ DEFAULT NULL,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Migrations for existing projects table (adds any missing columns safely)
DO $$
BEGIN
    -- user_id column
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'projects' AND column_name = 'user_id'
    ) THEN
        ALTER TABLE public.projects ADD COLUMN user_id UUID DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE;
    ELSE
        -- Ensure default auth.uid() is set
        ALTER TABLE public.projects ALTER COLUMN user_id SET DEFAULT auth.uid();
    END IF;

    -- is_bookmarked column
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'projects' AND column_name = 'is_bookmarked'
    ) THEN
        ALTER TABLE public.projects ADD COLUMN is_bookmarked BOOLEAN DEFAULT false NOT NULL;
    END IF;

    -- updated_at column
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'projects' AND column_name = 'updated_at'
    ) THEN
        ALTER TABLE public.projects ADD COLUMN updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL;
    END IF;

    -- deleted_at column (for recycle bin)
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'projects' AND column_name = 'deleted_at'
    ) THEN
        ALTER TABLE public.projects ADD COLUMN deleted_at TIMESTAMPTZ DEFAULT NULL;
    END IF;
END $$;

-- 3. Tasks Table
CREATE TABLE IF NOT EXISTS public.tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'idea' CHECK (status IN ('idea', 'working_on', 'done', 'tested')),
    user_id UUID DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
    deleted_at TIMESTAMPTZ DEFAULT NULL,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Migrations for existing tasks table (adds any missing columns safely)
DO $$
BEGIN
    -- user_id column
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'tasks' AND column_name = 'user_id'
    ) THEN
        ALTER TABLE public.tasks ADD COLUMN user_id UUID DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE;
    ELSE
        ALTER TABLE public.tasks ALTER COLUMN user_id SET DEFAULT auth.uid();
    END IF;

    -- deleted_at column (for recycle bin)
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'tasks' AND column_name = 'deleted_at'
    ) THEN
        ALTER TABLE public.tasks ADD COLUMN deleted_at TIMESTAMPTZ DEFAULT NULL;
    END IF;

    -- Migrate any leftover 'todo' status rows back to 'working_on'
    UPDATE public.tasks SET status = 'working_on' WHERE status = 'todo';

    -- Update check constraint to enforce standard 4 statuses ('idea', 'working_on', 'done', 'tested')
    ALTER TABLE public.tasks DROP CONSTRAINT IF EXISTS tasks_status_check;
    ALTER TABLE public.tasks ADD CONSTRAINT tasks_status_check CHECK (status IN ('idea', 'working_on', 'done', 'tested'));
END $$;

-- 4. High-Performance Indices for Fast Synchronization & Offline Querying
CREATE INDEX IF NOT EXISTS idx_projects_user_created ON public.projects(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tasks_user_created ON public.tasks(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tasks_project_id ON public.tasks(project_id);
CREATE INDEX IF NOT EXISTS idx_tasks_status ON public.tasks(status);
CREATE INDEX IF NOT EXISTS idx_projects_deleted_at ON public.projects(deleted_at);
CREATE INDEX IF NOT EXISTS idx_tasks_deleted_at ON public.tasks(deleted_at);
CREATE INDEX IF NOT EXISTS idx_projects_bookmarked ON public.projects(user_id, is_bookmarked) WHERE is_bookmarked = true;

-- 5. Row Level Security (RLS) Configuration
-- Enforce strict user-isolation policies (users only read & write their own rows)
ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;

-- Clean up any legacy or duplicate policies
DROP POLICY IF EXISTS "Allow public full access to projects" ON public.projects;
DROP POLICY IF EXISTS "Allow public full access to tasks" ON public.tasks;
DROP POLICY IF EXISTS "Users can only access their own projects" ON public.projects;
DROP POLICY IF EXISTS "Users can only access their own tasks" ON public.tasks;

-- Strict user-isolation policies
CREATE POLICY "Users can only access their own projects"
ON public.projects
FOR ALL
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can only access their own tasks"
ON public.tasks
FOR ALL
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- 6. Grant Permissions to Authenticated Users and Service Role
GRANT ALL ON TABLE public.projects TO authenticated;
GRANT ALL ON TABLE public.tasks TO authenticated;
GRANT ALL ON TABLE public.projects TO service_role;
GRANT ALL ON TABLE public.tasks TO service_role;

-- 7. Automated Triggers
-- 7a. Automatically update updated_at on projects whenever a project row is modified
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = timezone('utc'::text, now());
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_projects_updated_at ON public.projects;
CREATE TRIGGER trg_projects_updated_at
BEFORE UPDATE ON public.projects
FOR EACH ROW
EXECUTE FUNCTION public.handle_updated_at();

-- 7b. Automatically synchronize child tasks when a project is soft-deleted or restored
CREATE OR REPLACE FUNCTION public.handle_project_soft_delete()
RETURNS TRIGGER AS $$
BEGIN
    -- If project was soft-deleted, soft-delete its active tasks
    IF NEW.deleted_at IS NOT NULL AND OLD.deleted_at IS NULL THEN
        UPDATE public.tasks
        SET deleted_at = NEW.deleted_at
        WHERE project_id = NEW.id AND deleted_at IS NULL;
    -- If project was restored, restore its child tasks
    ELSIF NEW.deleted_at IS NULL AND OLD.deleted_at IS NOT NULL THEN
        UPDATE public.tasks
        SET deleted_at = NULL
        WHERE project_id = NEW.id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_project_soft_delete ON public.projects;
CREATE TRIGGER trg_project_soft_delete
AFTER UPDATE OF deleted_at ON public.projects
FOR EACH ROW
EXECUTE FUNCTION public.handle_project_soft_delete();

-- 8. Enable Realtime Replication for instant phone-to-PC sync
DO $$
BEGIN
    -- Add projects to realtime publication if not already present
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND tablename = 'projects'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.projects;
    END IF;

    -- Add tasks to realtime publication if not already present
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND tablename = 'tasks'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.tasks;
    END IF;
END $$;

-- Enable REPLICA IDENTITY FULL so update and delete payloads contain full row data for realtime
ALTER TABLE public.projects REPLICA IDENTITY FULL;
ALTER TABLE public.tasks REPLICA IDENTITY FULL;

-- 9. Recycle Bin Automated 30-Day Cleanup
CREATE OR REPLACE FUNCTION public.purge_expired_recycle_bin()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Permanently delete tasks soft-deleted over 30 days ago
    DELETE FROM public.tasks
    WHERE deleted_at IS NOT NULL
      AND deleted_at < (now() - INTERVAL '30 days');

    -- Permanently delete projects soft-deleted over 30 days ago
    DELETE FROM public.projects
    WHERE deleted_at IS NOT NULL
      AND deleted_at < (now() - INTERVAL '30 days');
END;
$$;

-- Schedule automatic daily cleanup using pg_cron (if pg_cron extension is enabled)
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_extension WHERE extname = 'pg_cron'
    ) THEN
        -- Safely unschedule existing job if present to avoid duplicate name error
        IF EXISTS (
            SELECT 1 FROM cron.job WHERE jobname = 'purge-expired-recycle-bin-daily'
        ) THEN
            PERFORM cron.unschedule('purge-expired-recycle-bin-daily');
        END IF;

        PERFORM cron.schedule(
            'purge-expired-recycle-bin-daily',
            '0 3 * * *', -- Every day at 3:00 AM UTC
            'SELECT public.purge_expired_recycle_bin();'
        );
    END IF;
END $$;

-- ==============================================================================
-- 10. (OPTIONAL) Data Migration Helper for Pre-Auth Rows
-- ==============================================================================
-- If you created projects or tasks before logging in with your Supabase account,
-- their `user_id` will be NULL and RLS will hide them from your account.
-- To attach all unowned rows to your authenticated user account, uncomment and run:
--
-- UPDATE public.projects 
-- SET user_id = auth.uid() 
-- WHERE user_id IS NULL;
--
-- UPDATE public.tasks 
-- SET user_id = auth.uid() 
-- WHERE user_id IS NULL;
-- ==============================================================================
