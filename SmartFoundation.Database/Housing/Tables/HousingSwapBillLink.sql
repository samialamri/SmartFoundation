CREATE TABLE [Housing].[HousingSwapBillLink] (
    [housingSwapBillLinkID]                BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapFinancialPreparationID_FK] BIGINT          NOT NULL,
    [BillsID_FK]                           BIGINT          NOT NULL,
    [LinkRole]                             TINYINT         NOT NULL,
    [OriginalBillsID_FK]                   BIGINT          NULL,
    [OriginalBillActive]                   BIT             NULL,
    [OriginalCanceledBy]                   NVARCHAR (1000) NULL,
    [OriginalCanceledDate]                 DATETIME        NULL,
    [IsActive]                             BIT             CONSTRAINT [DF_HSBL_Active] DEFAULT ((1)) NOT NULL,
    [closedAt]                             DATETIME2 (3)   NULL,
    [closeReason]                          NVARCHAR (1000) NULL,
    [IdaraID]                              INT             NOT NULL,
    [entryDate]                            DATETIME2 (3)   CONSTRAINT [DF_HSBL_Date] DEFAULT (sysdatetime()) NOT NULL,
    [entryData]                            NVARCHAR (20)   NOT NULL,
    [hostName]                             NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HSBL] PRIMARY KEY CLUSTERED ([housingSwapBillLinkID] ASC),
    CONSTRAINT [CK_HSBL_Active] CHECK ([IsActive]=(1) AND [closedAt] IS NULL OR [IsActive]=(0) AND [closedAt] IS NOT NULL AND [closeReason] IS NOT NULL),
    CONSTRAINT [CK_HSBL_Role] CHECK (([LinkRole]=(2) OR [LinkRole]=(1)) AND [OriginalBillsID_FK] IS NULL AND [OriginalBillActive] IS NULL AND [OriginalCanceledBy] IS NULL AND [OriginalCanceledDate] IS NULL OR [LinkRole]=(3) AND [OriginalBillsID_FK] IS NULL AND [OriginalBillActive] IS NOT NULL OR [LinkRole]=(4) AND [OriginalBillsID_FK] IS NOT NULL AND [OriginalBillsID_FK]<>[BillsID_FK] AND [OriginalBillActive] IS NULL AND [OriginalCanceledBy] IS NULL AND [OriginalCanceledDate] IS NULL),
    CONSTRAINT [FK_HSBL_Bill] FOREIGN KEY ([BillsID_FK]) REFERENCES [Housing].[Bills] ([BillsID]),
    CONSTRAINT [FK_HSBL_Original] FOREIGN KEY ([OriginalBillsID_FK]) REFERENCES [Housing].[Bills] ([BillsID]),
    CONSTRAINT [FK_HSBL_Preparation] FOREIGN KEY ([housingSwapFinancialPreparationID_FK]) REFERENCES [Housing].[HousingSwapFinancialPreparation] ([housingSwapFinancialPreparationID]),
    CONSTRAINT [UQ_HSBL_PreparationBill] UNIQUE NONCLUSTERED ([housingSwapFinancialPreparationID_FK] ASC, [BillsID_FK] ASC)
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSBL_ActiveMutation]
    ON [Housing].[HousingSwapBillLink]([BillsID_FK] ASC) WHERE ([IsActive]=(1) AND [LinkRole]>(1));

