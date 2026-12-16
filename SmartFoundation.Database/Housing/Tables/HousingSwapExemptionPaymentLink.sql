CREATE TABLE [Housing].[HousingSwapExemptionPaymentLink] (
    [housingSwapExemptionPaymentLinkID] BIGINT         IDENTITY (1, 1) NOT NULL,
    [housingSwapBillLinkID_FK]          BIGINT         NOT NULL,
    [residentRentExemptionPaymentID_FK] BIGINT         NOT NULL,
    [IdaraID]                           INT            NOT NULL,
    [entryDate]                         DATETIME2 (3)  CONSTRAINT [DF_HSEPL_Date] DEFAULT (sysdatetime()) NOT NULL,
    [entryData]                         NVARCHAR (20)  NOT NULL,
    [hostName]                          NVARCHAR (200) NULL,
    CONSTRAINT [PK_HSEPL] PRIMARY KEY CLUSTERED ([housingSwapExemptionPaymentLinkID] ASC),
    CONSTRAINT [FK_HSEPL_BillLink] FOREIGN KEY ([housingSwapBillLinkID_FK]) REFERENCES [Housing].[HousingSwapBillLink] ([housingSwapBillLinkID]),
    CONSTRAINT [FK_HSEPL_Payment] FOREIGN KEY ([residentRentExemptionPaymentID_FK]) REFERENCES [Housing].[ResidentRentExemptionPayment] ([residentRentExemptionPaymentID]),
    CONSTRAINT [UQ_HSEPL_Payment] UNIQUE NONCLUSTERED ([residentRentExemptionPaymentID_FK] ASC)
);


GO
CREATE NONCLUSTERED INDEX [IX_HSEPL_BillLink]
    ON [Housing].[HousingSwapExemptionPaymentLink]([housingSwapBillLinkID_FK] ASC);

