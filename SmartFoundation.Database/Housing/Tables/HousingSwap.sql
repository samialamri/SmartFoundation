CREATE TABLE [Housing].[HousingSwap] (
    [housingSwapID]           BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapRequestID_FK] BIGINT          NOT NULL,
    [housingSwapTypeID_FK]    INT             NOT NULL,
    [housingSwapStatusID_FK]  INT             NOT NULL,
    [IsClosed]                BIT             NOT NULL,
    [startedAt]               DATETIME        NULL,
    [closedAt]                DATETIME        NULL,
    [closeReason]             NVARCHAR (1000) NULL,
    [rowVersion]              ROWVERSION      NOT NULL,
    [IdaraID]                 INT             NULL,
    [entryDate]               DATETIME        NULL,
    [entryData]               NVARCHAR (20)   NULL,
    [hostName]                NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HousingSwap] PRIMARY KEY CLUSTERED ([housingSwapID] ASC),
    CONSTRAINT [CK_HS_Closed] CHECK ([IsClosed]=(0) AND [closedAt] IS NULL OR [IsClosed]=(1) AND [closedAt] IS NOT NULL),
    CONSTRAINT [FK_HS_Request] FOREIGN KEY ([housingSwapRequestID_FK]) REFERENCES [Housing].[HousingSwapRequest] ([housingSwapRequestID]),
    CONSTRAINT [FK_HS_Status] FOREIGN KEY ([housingSwapStatusID_FK], [IsClosed]) REFERENCES [Housing].[HousingSwapStatus] ([housingSwapStatusID], [IsClosed]),
    CONSTRAINT [FK_HS_Type] FOREIGN KEY ([housingSwapTypeID_FK]) REFERENCES [Housing].[HousingSwapType] ([housingSwapTypeID])
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HS_OneOpenPerRequest]
    ON [Housing].[HousingSwap]([housingSwapRequestID_FK] ASC) WHERE ([IsClosed]=(0));

