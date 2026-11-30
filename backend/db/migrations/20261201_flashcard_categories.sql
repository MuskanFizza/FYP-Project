IF COL_LENGTH('dbo.flashcards', 'category') IS NULL
BEGIN
    ALTER TABLE dbo.flashcards
        ADD category NVARCHAR(100) NULL;
END;
GO
