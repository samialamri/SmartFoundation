CREATE TABLE [Housing].[HousingSwapFinancialPreparation] (
    [housingSwapFinancialPreparationID] BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapDetailsID_FK]           BIGINT          NOT NULL,
    [PreparationVersion]                INT             NOT NULL,
    [OccupancyStartDate]                DATE            NOT NULL,
    [FinancialCutoffDate]               DATE            NULL,
    [PreparationStatus]                 TINYINT         CONSTRAINT [DF_HSFP_Status] DEFAULT ((1)) NOT NULL,
    [IsClosed]                          BIT             CONSTRAINT [DF_HSFP_Closed] DEFAULT ((0)) NOT NULL,
    [ExitRequestActionID_FK]            BIGINT          NULL,
    [preparedAt]                        DATETIME2 (3)   NULL,
    [preparedBy]                        NVARCHAR (20)   NULL,
    [closedAt]                          DATETIME2 (3)   NULL,
    [closeReason]                       NVARCHAR (1000) NULL,
    [IdaraID]                           INT             NOT NULL,
    [entryDate]                         DATETIME2 (3)   CONSTRAINT [DF_HSFP_Date] DEFAULT (sysdatetime()) NOT NULL,
    [entryData]                         NVARCHAR (20)   NOT NULL,
    [hostName]                          NVARCHAR (200)  NULL,
    [rowVersion]                        ROWVERSION      NOT NULL,
    CONSTRAINT [PK_HSFP] PRIMARY KEY CLUSTERED ([housingSwapFinancialPreparationID] ASC),
    CONSTRAINT [CK_HSFP_Dates] CHECK ([FinancialCutoffDate] IS NULL OR [FinancialCutoffDate]>=[OccupancyStartDate]),
    CONSTRAINT [CK_HSFP_Prepared] CHECK ([preparedAt] IS NULL AND [preparedBy] IS NULL OR [preparedAt] IS NOT NULL AND [preparedBy] IS NOT NULL AND [FinancialCutoffDate] IS NOT NULL),
    CONSTRAINT [CK_HSFP_Ready] CHECK ([PreparationStatus]<>(2) OR [preparedAt] IS NOT NULL AND [FinancialCutoffDate] IS NOT NULL),
    CONSTRAINT [CK_HSFP_Status] CHECK (([PreparationStatus]=(3) OR [PreparationStatus]=(2) OR [PreparationStatus]=(1)) AND [IsClosed]=(0) AND [closedAt] IS NULL AND [ExitRequestActionID_FK] IS NULL OR [PreparationStatus]=(4) AND [IsClosed]=(1) AND [closedAt] IS NOT NULL AND [ExitRequestActionID_FK] IS NOT NULL AND [preparedAt] IS NOT NULL OR [PreparationStatus]=(5) AND [IsClosed]=(1) AND [closedAt] IS NOT NULL AND [ExitRequestActionID_FK] IS NULL),
    CONSTRAINT [CK_HSFP_Version] CHECK ([PreparationVersion]>(0)),
    CONSTRAINT [FK_HSFP_Details] FOREIGN KEY ([housingSwapDetailsID_FK]) REFERENCES [Housing].[HousingSwapDetails] ([housingSwapDetailsID]),
    CONSTRAINT [FK_HSFP_Exit] FOREIGN KEY ([ExitRequestActionID_FK]) REFERENCES [Housing].[ExitFinancialProcessingCycle] ([ExitRequestActionID_FK]),
    CONSTRAINT [UQ_HSFP_Version] UNIQUE NONCLUSTERED ([housingSwapDetailsID_FK] ASC, [PreparationVersion] ASC)
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSFP_Exit]
    ON [Housing].[HousingSwapFinancialPreparation]([ExitRequestActionID_FK] ASC) WHERE ([ExitRequestActionID_FK] IS NOT NULL);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSFP_Open]
    ON [Housing].[HousingSwapFinancialPreparation]([housingSwapDetailsID_FK] ASC) WHERE ([IsClosed]=(0));

