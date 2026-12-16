CREATE TABLE [Housing].[HousingSwapType] (
    [housingSwapTypeID]       INT            NOT NULL,
    [housingSwapTypeName_A]   NVARCHAR (100) NOT NULL,
    [housingSwapTypeName_E]   NVARCHAR (100) NULL,
    [housingSwapTypeSequence] INT            NOT NULL,
    [housingSwapTypeActive]   BIT            NOT NULL,
    [IdaraID]                 INT            NULL,
    [entryDate]               DATETIME       NULL,
    [entryData]               NVARCHAR (20)  NULL,
    [hostName]                NVARCHAR (200) NULL,
    CONSTRAINT [PK_HousingSwapType] PRIMARY KEY CLUSTERED ([housingSwapTypeID] ASC)
);

