CREATE TABLE [Housing].[HousingSwapRequestHistory] (
    [housingSwapRequestHistoryID] BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapRequestID_FK]     BIGINT          NOT NULL,
    [previousStatusID_FK]         INT             NULL,
    [newStatusID_FK]              INT             NOT NULL,
    [performedByUsersID_FK]       BIGINT          NOT NULL,
    [reason]                      NVARCHAR (1000) NULL,
    [decisionNumber]              NVARCHAR (100)  NULL,
    [decisionDate]                DATE            NULL,
    [relatedActionID_FK]          BIGINT          NULL,
    [IdaraID]                     INT             NULL,
    [entryDate]                   DATETIME        NULL,
    [entryData]                   NVARCHAR (20)   NULL,
    [hostName]                    NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HousingSwapRequestHistory] PRIMARY KEY CLUSTERED ([housingSwapRequestHistoryID] ASC),
    CONSTRAINT [FK_HSRH_Action] FOREIGN KEY ([relatedActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSRH_NewStatus] FOREIGN KEY ([newStatusID_FK]) REFERENCES [Housing].[HousingSwapRequestStatus] ([housingSwapRequestStatusID]),
    CONSTRAINT [FK_HSRH_PreviousStatus] FOREIGN KEY ([previousStatusID_FK]) REFERENCES [Housing].[HousingSwapRequestStatus] ([housingSwapRequestStatusID]),
    CONSTRAINT [FK_HSRH_Request] FOREIGN KEY ([housingSwapRequestID_FK]) REFERENCES [Housing].[HousingSwapRequest] ([housingSwapRequestID]),
    CONSTRAINT [FK_HSRH_User] FOREIGN KEY ([performedByUsersID_FK]) REFERENCES [dbo].[Users] ([usersID])
);


GO
CREATE NONCLUSTERED INDEX [IX_HSRH_Request]
    ON [Housing].[HousingSwapRequestHistory]([housingSwapRequestID_FK] ASC, [housingSwapRequestHistoryID] ASC);

