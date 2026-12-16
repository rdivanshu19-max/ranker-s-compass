CREATE TABLE public.learning_videos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  description text NOT NULL DEFAULT '',
  subject text NOT NULL DEFAULT '',
  chapter text NOT NULL DEFAULT '',
  category text NOT NULL DEFAULT 'concept',
  video_path text,
  drive_url text,
  thumbnail_path text,
  duration_seconds integer,
  published boolean NOT NULL DEFAULT false,
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT learning_videos_category_check CHECK (category IN ('concept', 'revision', 'practice')),
  CONSTRAINT learning_videos_source_check CHECK ((video_path IS NOT NULL AND drive_url IS NULL) OR (video_path IS NULL AND drive_url IS NOT NULL)),
  CONSTRAINT learning_videos_duration_check CHECK (duration_seconds IS NULL OR duration_seconds >= 0),
  CONSTRAINT learning_videos_drive_url_check CHECK (drive_url IS NULL OR drive_url ~ '^https://')
);

CREATE INDEX learning_videos_published_created_idx ON public.learning_videos (published, created_at DESC);
CREATE INDEX learning_videos_subject_chapter_idx ON public.learning_videos (subject, chapter);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.learning_videos TO authenticated;
GRANT ALL ON public.learning_videos TO service_role;
ALTER TABLE public.learning_videos ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Signed-in students read published videos and staff read all" ON public.learning_videos
  FOR SELECT TO authenticated
  USING (
    published
    OR (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
    OR (SELECT public.has_role((SELECT auth.uid()), 'moderator'::public.app_role))
  );
CREATE POLICY "Staff add learning videos" ON public.learning_videos
  FOR INSERT TO authenticated
  WITH CHECK (
    (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
    OR (SELECT public.has_role((SELECT auth.uid()), 'moderator'::public.app_role))
  );
CREATE POLICY "Staff edit learning videos" ON public.learning_videos
  FOR UPDATE TO authenticated
  USING (
    (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
    OR (SELECT public.has_role((SELECT auth.uid()), 'moderator'::public.app_role))
  )
  WITH CHECK (
    (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
    OR (SELECT public.has_role((SELECT auth.uid()), 'moderator'::public.app_role))
  );
CREATE POLICY "Admins delete learning videos" ON public.learning_videos
  FOR DELETE TO authenticated
  USING ((SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role)));

CREATE TABLE public.learning_video_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  video_id uuid NOT NULL REFERENCES public.learning_videos(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  note text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, video_id)
);
CREATE INDEX learning_video_notes_video_id_idx ON public.learning_video_notes (video_id);
CREATE INDEX learning_video_notes_user_updated_idx ON public.learning_video_notes (user_id, updated_at DESC);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.learning_video_notes TO authenticated;
GRANT ALL ON public.learning_video_notes TO service_role;
ALTER TABLE public.learning_video_notes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Students read their own video notes" ON public.learning_video_notes FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY "Students write their own video notes" ON public.learning_video_notes FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY "Students update their own video notes" ON public.learning_video_notes FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY "Students delete their own video notes" ON public.learning_video_notes FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE TABLE public.saved_learning_videos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  video_id uuid NOT NULL REFERENCES public.learning_videos(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, video_id)
);
CREATE INDEX saved_learning_videos_video_id_idx ON public.saved_learning_videos (video_id);
CREATE INDEX saved_learning_videos_user_created_idx ON public.saved_learning_videos (user_id, created_at DESC);
GRANT SELECT, INSERT, DELETE ON public.saved_learning_videos TO authenticated;
GRANT ALL ON public.saved_learning_videos TO service_role;
ALTER TABLE public.saved_learning_videos ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Students read their own saved videos" ON public.saved_learning_videos FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY "Students save videos to their own library" ON public.saved_learning_videos FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY "Students remove videos from their own library" ON public.saved_learning_videos FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE TRIGGER learning_videos_updated_at BEFORE UPDATE ON public.learning_videos FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER learning_video_notes_updated_at BEFORE UPDATE ON public.learning_video_notes FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE POLICY "Staff upload Rankers Shorts media" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'rankers-video-content'
    AND (storage.foldername(name))[1] IN ('videos', 'thumbnails')
    AND (storage.foldername(name))[2] = (SELECT auth.uid())::text
    AND (
      (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
      OR (SELECT public.has_role((SELECT auth.uid()), 'moderator'::public.app_role))
    )
  );
CREATE POLICY "Students and staff read authorized Rankers Shorts media" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'rankers-video-content'
    AND (
      (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
      OR (SELECT public.has_role((SELECT auth.uid()), 'moderator'::public.app_role))
      OR EXISTS (
        SELECT 1 FROM public.learning_videos v
        WHERE v.published
          AND (v.video_path = storage.objects.name OR v.thumbnail_path = storage.objects.name)
      )
    )
  );
CREATE POLICY "Admins delete Rankers Shorts media" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'rankers-video-content'
    AND (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
  );
CREATE POLICY "Admins update Rankers Shorts media" ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'rankers-video-content'
    AND (SELECT public.has_role((SELECT auth.uid()), 'admin'::public.app_role))
  )
  WITH CHECK (bucket_id = 'rankers-video-content');