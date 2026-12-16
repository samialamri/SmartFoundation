CREATE TABLE [Housing].[HousingSwapRequestStatus] (
    [housingSwapRequestStatusID]       INT            NOT NULL,
    [housingSwapRequestStatusName_A]   NVARCHAR (100) NOT NULL,
    [housingSwapRequestStatusName_E]   NVARCHAR (100) NULL,
    [housingSwapRequestStatusSequence] INT            NOT NULL,
    [housingSwapRequestStatusActive]   BIT            NOT NULL,
    [IsClosed]                         BIT            NOT NULL,
    [IdaraID]                          INT            NULL,
    [entryDate]                        DATETIME       NULL,
    [entryData]                        NVARCHAR (20)  NULL,
    [hostName]                         NVARCHAR (200) NULL,
    CONSTRAINT [PK_HousingSwapRequestStatus] PRIMARY KEY CLUSTERED ([housingSwapRequestStatusID] ASC),
    CONSTRAINT [UQ_HousingSwapRequestStatus_Closed] UNIQUE NONCLUSTERED ([housingSwapRequestStatusID] ASC, [IsClosed] ASC)
);

