CREATE TABLE [Housing].[HousingSwapStatus] (
    [housingSwapStatusID]       INT            NOT NULL,
    [housingSwapStatusName_A]   NVARCHAR (100) NOT NULL,
    [housingSwapStatusName_E]   NVARCHAR (100) NULL,
    [housingSwapStatusSequence] INT            NOT NULL,
    [housingSwapStatusActive]   BIT            NOT NULL,
    [IsClosed]                  BIT            NOT NULL,
    [IdaraID]                   INT            NULL,
    [entryDate]                 DATETIME       NULL,
    [entryData]                 NVARCHAR (20)  NULL,
    [hostName]                  NVARCHAR (200) NULL,
    CONSTRAINT [PK_HousingSwapStatus] PRIMARY KEY CLUSTERED ([housingSwapStatusID] ASC),
    CONSTRAINT [UQ_HousingSwapStatus_Closed] UNIQUE NONCLUSTERED ([housingSwapStatusID] ASC, [IsClosed] ASC)
);

