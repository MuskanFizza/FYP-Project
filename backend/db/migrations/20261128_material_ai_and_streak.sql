IF COL_LENGTH('dbo.materials', 'week_no') IS NULL
BEGIN
    ALTER TABLE dbo.materials ADD week_no INT NULL;
END;
GO

IF COL_LENGTH('dbo.quizzes', 'material_id') IS NULL
BEGIN
    ALTER TABLE dbo.quizzes ADD material_id INT NULL;
END;
GO

IF NOT EXISTS (
    SELECT 1
    FROM sys.foreign_keys
    WHERE name = 'FK_quizzes_materials'
      AND parent_object_id = OBJECT_ID('dbo.quizzes')
)
BEGIN
    ALTER TABLE dbo.quizzes
        ADD CONSTRAINT FK_quizzes_materials
        FOREIGN KEY (material_id) REFERENCES dbo.materials(material_id);
END;
GO

IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes
    WHERE name = 'IX_quizzes_material_id'
      AND object_id = OBJECT_ID('dbo.quizzes')
)
BEGIN
    CREATE INDEX IX_quizzes_material_id ON dbo.quizzes(material_id);
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_sync_study_time
    @student_id INT,
    @added_seconds INT,
    @goal_seconds INT = 900
AS
BEGIN
    SET NOCOUNT ON;

    IF @added_seconds < 0 OR @goal_seconds <= 0
        THROW 50001, 'Added study seconds must be non-negative and the daily goal must be positive.', 1;

    DECLARE @today DATE = CAST(GETDATE() AS DATE);
    DECLARE @yesterday DATE = DATEADD(DAY, -1, @today);

    IF EXISTS (
        SELECT 1
        FROM dbo.daily_study_logs
        WHERE student_id = @student_id AND study_date = @today
    )
    BEGIN
        UPDATE dbo.daily_study_logs
        SET active_seconds = active_seconds + @added_seconds,
            goal_met = CASE WHEN active_seconds + @added_seconds >= @goal_seconds THEN 1 ELSE 0 END,
            last_synced_at = GETDATE()
        WHERE student_id = @student_id AND study_date = @today;
    END
    ELSE
    BEGIN
        INSERT INTO dbo.daily_study_logs
            (student_id, study_date, active_seconds, goal_met, last_synced_at)
        VALUES
            (@student_id, @today, @added_seconds,
             CASE WHEN @added_seconds >= @goal_seconds THEN 1 ELSE 0 END,
             GETDATE());
    END;

    DECLARE @streak INT = 0;
    DECLARE @check_date DATE;

    IF EXISTS (
        SELECT 1
        FROM dbo.daily_study_logs
        WHERE student_id = @student_id AND study_date = @today AND goal_met = 1
    )
        SET @check_date = @today;
    ELSE IF EXISTS (
        SELECT 1
        FROM dbo.daily_study_logs
        WHERE student_id = @student_id AND study_date = @yesterday AND goal_met = 1
    )
        SET @check_date = @yesterday;
    ELSE
        SET @check_date = NULL;

    WHILE @check_date IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM dbo.daily_study_logs
            WHERE student_id = @student_id AND study_date = @check_date AND goal_met = 1
        )
        BEGIN
            SET @streak = @streak + 1;
            SET @check_date = DATEADD(DAY, -1, @check_date);
        END
        ELSE
        BEGIN
            SET @check_date = NULL;
        END;
    END;

    SELECT
        @student_id AS student_id,
        @today AS study_date,
        active_seconds,
        goal_met,
        @streak AS current_streak
    FROM dbo.daily_study_logs
    WHERE student_id = @student_id AND study_date = @today;
END;
GO
