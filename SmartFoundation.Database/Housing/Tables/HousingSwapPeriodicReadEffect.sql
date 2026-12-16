CREATE TABLE [Housing].[HousingSwapPeriodicReadEffect] (
    [housingSwapPeriodicReadEffectID] BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapMeterReadID_FK]       BIGINT          NOT NULL,
    [housingSwapBillLinkID_FK]        BIGINT          NOT NULL,
    [originalMeterReadID_FK]          INT             NOT NULL,
    [billPeriodID_FK]                 INT             NOT NULL,
    [OriginalReadActive]              BIT             NOT NULL,
    [OriginalReadCanceledBy]          NVARCHAR (1000) NULL,
    [IsActive]                        BIT             CONSTRAINT [DF_HSPRE_Active] DEFAULT ((1)) NOT NULL,
    [closedAt]                        DATETIME2 (3)   NULL,
    [closedBy]                        NVARCHAR (20)   NULL,
    [closeReason]                     NVARCHAR (1000) NULL,
    [IdaraID]                         INT             NOT NULL,
    [entryDate]                       DATETIME2 (3)   CONSTRAINT [DF_HSPRE_Date] DEFAULT (sysdatetime()) NOT NULL,
    [entryData]                       NVARCHAR (20)   NOT NULL,
    [hostName]                        NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HSPRE] PRIMARY KEY CLUSTERED ([housingSwapPeriodicReadEffectID] ASC),
    CONSTRAINT [CK_HSPRE_Active] CHECK ([IsActive]=(1) AND [closedAt] IS NULL AND [closedBy] IS NULL AND [closeReason] IS NULL OR [IsActive]=(0) AND [closedAt] IS NOT NULL AND [closedBy] IS NOT NULL AND [closeReason] IS NOT NULL),
    CONSTRAINT [CK_HSPRE_Original] CHECK ([OriginalReadActive]=(1)),
    CONSTRAINT [FK_HSPRE_BillLink] FOREIGN KEY ([housingSwapBillLinkID_FK]) REFERENCES [Housing].[HousingSwapBillLink] ([housingSwapBillLinkID]),
    CONSTRAINT [FK_HSPRE_OriginalRead] FOREIGN KEY ([originalMeterReadID_FK]) REFERENCES [Housing].[MeterRead] ([meterReadID]),
    CONSTRAINT [FK_HSPRE_Period] FOREIGN KEY ([billPeriodID_FK]) REFERENCES [Housing].[BillPeriod] ([billPeriodID]),
    CONSTRAINT [FK_HSPRE_SwapRead] FOREIGN KEY ([housingSwapMeterReadID_FK]) REFERENCES [Housing].[HousingSwapMeterRead] ([housingSwapMeterReadID]),
    CONSTRAINT [UQ_HSPRE_BillLink] UNIQUE NONCLUSTERED ([housingSwapBillLinkID_FK] ASC)
);


GO
CREATE NONCLUSTERED INDEX [IX_HSPRE_SwapRead]
    ON [Housing].[HousingSwapPeriodicReadEffect]([housingSwapMeterReadID_FK] ASC);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSPRE_ActiveRead]
    ON [Housing].[HousingSwapPeriodicReadEffect]([originalMeterReadID_FK] ASC) WHERE ([IsActive]=(1));

