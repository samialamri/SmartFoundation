CREATE TABLE [Housing].[HousingSwapExemptionClosure] (
    [housingSwapExemptionClosureID]        BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapFinancialPreparationID_FK] BIGINT          NOT NULL,
    [residentRentExemptionID_FK]           BIGINT          NOT NULL,
    [exemptionTypeID_FK]                   BIGINT          NOT NULL,
    [exemptionPercentage]                  INT             NOT NULL,
    [OriginalStartDate]                    DATETIME        NOT NULL,
    [OriginalEndDate]                      DATETIME        NULL,
    [AppliedEndDate]                       DATE            NOT NULL,
    [OriginalActive]                       BIT             NOT NULL,
    [IsActive]                             BIT             CONSTRAINT [DF_HSEC_Active] DEFAULT ((1)) NOT NULL,
    [appliedAt]                            DATETIME2 (3)   NULL,
    [appliedBy]                            NVARCHAR (20)   NULL,
    [closedAt]                             DATETIME2 (3)   NULL,
    [closedBy]                             NVARCHAR (20)   NULL,
    [closeReason]                          NVARCHAR (1000) NULL,
    [IdaraID]                              INT             NOT NULL,
    [entryDate]                            DATETIME2 (3)   CONSTRAINT [DF_HSEC_Date] DEFAULT (sysdatetime()) NOT NULL,
    [entryData]                            NVARCHAR (20)   NOT NULL,
    [hostName]                             NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HSEC] PRIMARY KEY CLUSTERED ([housingSwapExemptionClosureID] ASC),
    CONSTRAINT [CK_HSEC_Active] CHECK ([IsActive]=(1) AND [closedAt] IS NULL AND [closedBy] IS NULL OR [IsActive]=(0) AND [closedAt] IS NOT NULL AND [closedBy] IS NOT NULL AND [closeReason] IS NOT NULL),
    CONSTRAINT [CK_HSEC_Applied] CHECK ([appliedAt] IS NULL AND [appliedBy] IS NULL OR [appliedAt] IS NOT NULL AND [appliedBy] IS NOT NULL),
    CONSTRAINT [CK_HSEC_Dates] CHECK ([OriginalActive]=(1) AND [AppliedEndDate]>=CONVERT([date],[OriginalStartDate]) AND ([OriginalEndDate] IS NULL OR [AppliedEndDate]<CONVERT([date],[OriginalEndDate]))),
    CONSTRAINT [CK_HSEC_Percentage] CHECK ([exemptionPercentage]>=(1) AND [exemptionPercentage]<=(100)),
    CONSTRAINT [FK_HSEC_Exemption] FOREIGN KEY ([residentRentExemptionID_FK]) REFERENCES [Housing].[ResidentRentExemption] ([residentRentExemptionID]),
    CONSTRAINT [FK_HSEC_Preparation] FOREIGN KEY ([housingSwapFinancialPreparationID_FK]) REFERENCES [Housing].[HousingSwapFinancialPreparation] ([housingSwapFinancialPreparationID]),
    CONSTRAINT [FK_HSEC_Type] FOREIGN KEY ([exemptionTypeID_FK]) REFERENCES [Housing].[ResidentRentExemptionType] ([ResidentRentExemptionTypeID]),
    CONSTRAINT [UQ_HSEC_PreparationExemption] UNIQUE NONCLUSTERED ([housingSwapFinancialPreparationID_FK] ASC, [residentRentExemptionID_FK] ASC)
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSEC_Active]
    ON [Housing].[HousingSwapExemptionClosure]([residentRentExemptionID_FK] ASC) WHERE ([IsActive]=(1));

