CREATE TABLE [Housing].[HousingSwapRequest] (
    [housingSwapRequestID]          BIGINT          IDENTITY (1, 1) NOT NULL,
    [residentInfoID_FK]             BIGINT          NOT NULL,
    [sourceBuildingDetailsID_FK]    BIGINT          NOT NULL,
    [sourceOccupancyActionID_FK]    BIGINT          NOT NULL,
    [rootActionID_FK]               BIGINT          NOT NULL,
    [housingSwapTypeID_FK]          INT             NOT NULL,
    [housingSwapRequestStatusID_FK] INT             NOT NULL,
    [IsClosed]                      BIT             NOT NULL,
    [requestedBedrooms]             INT             NULL,
    [requestedPreferences]          NVARCHAR (1000) NULL,
    [requestReason]                 NVARCHAR (1000) NULL,
    [decisionNumber]                NVARCHAR (100)  NULL,
    [decisionDate]                  DATE            NULL,
    [approvedByUsersID_FK]          BIGINT          NULL,
    [approvedAt]                    DATETIME        NULL,
    [closedAt]                      DATETIME        NULL,
    [closeReason]                   NVARCHAR (1000) NULL,
    [rowVersion]                    ROWVERSION      NOT NULL,
    [IdaraID]                       INT             NULL,
    [entryDate]                     DATETIME        NULL,
    [entryData]                     NVARCHAR (20)   NULL,
    [hostName]                      NVARCHAR (200)  NULL,
    [secondResidentInfoID_FK]       BIGINT          NULL,
    [secondRootActionID_FK]         BIGINT          NULL,
    [secondOccupancyActionID_FK]    BIGINT          NULL,
    [secondBuildingDetailsID_FK]    BIGINT          NULL,
    [consentDate]                   DATE            NULL,
    [consentReference]              NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HousingSwapRequest] PRIMARY KEY CLUSTERED ([housingSwapRequestID] ASC),
    CONSTRAINT [CK_HSR_Approval] CHECK ([approvedByUsersID_FK] IS NULL AND [approvedAt] IS NULL AND [decisionNumber] IS NULL AND [decisionDate] IS NULL OR [approvedByUsersID_FK] IS NOT NULL AND [approvedAt] IS NOT NULL AND [decisionDate] IS NOT NULL AND ([decisionNumber] IS NULL OR len(ltrim(rtrim([decisionNumber])))>(0))),
    CONSTRAINT [CK_HSR_Bedrooms] CHECK ([requestedBedrooms] IS NULL OR [requestedBedrooms]>(0)),
    CONSTRAINT [CK_HSR_Closed] CHECK ([IsClosed]=(0) AND [closedAt] IS NULL OR [IsClosed]=(1) AND [closedAt] IS NOT NULL),
    CONSTRAINT [CK_HSR_ConsentPairs] CHECK ([consentDate] IS NULL AND [consentReference] IS NULL OR [consentDate] IS NOT NULL AND [consentReference] IS NOT NULL AND len(ltrim(rtrim([consentReference])))>(0)),
    CONSTRAINT [CK_HSR_MutualParties] CHECK ([housingSwapTypeID_FK]=(1) AND [secondResidentInfoID_FK] IS NULL AND [secondRootActionID_FK] IS NULL AND [secondOccupancyActionID_FK] IS NULL AND [secondBuildingDetailsID_FK] IS NULL OR [housingSwapTypeID_FK]=(2) AND [IsClosed]=(1) AND [housingSwapRequestStatusID_FK]=(8) AND [secondResidentInfoID_FK] IS NULL AND [secondRootActionID_FK] IS NULL AND [secondOccupancyActionID_FK] IS NULL AND [secondBuildingDetailsID_FK] IS NULL AND [consentDate] IS NULL AND [consentReference] IS NULL OR [housingSwapTypeID_FK]=(2) AND [secondResidentInfoID_FK] IS NOT NULL AND [secondRootActionID_FK] IS NOT NULL AND [secondOccupancyActionID_FK] IS NOT NULL AND [secondBuildingDetailsID_FK] IS NOT NULL AND [secondResidentInfoID_FK]<>[residentInfoID_FK] AND [secondRootActionID_FK]<>[rootActionID_FK] AND [secondOccupancyActionID_FK]<>[sourceOccupancyActionID_FK] AND [secondBuildingDetailsID_FK]<>[sourceBuildingDetailsID_FK]),
    CONSTRAINT [FK_HSR_Approver] FOREIGN KEY ([approvedByUsersID_FK]) REFERENCES [dbo].[Users] ([usersID]),
    CONSTRAINT [FK_HSR_Building] FOREIGN KEY ([sourceBuildingDetailsID_FK]) REFERENCES [Housing].[BuildingDetails] ([buildingDetailsID]),
    CONSTRAINT [FK_HSR_Occupancy] FOREIGN KEY ([sourceOccupancyActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSR_Resident] FOREIGN KEY ([residentInfoID_FK]) REFERENCES [Housing].[ResidentInfo] ([residentInfoID]),
    CONSTRAINT [FK_HSR_Root] FOREIGN KEY ([rootActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSR_SecondBuilding] FOREIGN KEY ([secondBuildingDetailsID_FK]) REFERENCES [Housing].[BuildingDetails] ([buildingDetailsID]),
    CONSTRAINT [FK_HSR_SecondOccupancy] FOREIGN KEY ([secondOccupancyActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSR_SecondResident] FOREIGN KEY ([secondResidentInfoID_FK]) REFERENCES [Housing].[ResidentInfo] ([residentInfoID]),
    CONSTRAINT [FK_HSR_SecondRoot] FOREIGN KEY ([secondRootActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSR_Status] FOREIGN KEY ([housingSwapRequestStatusID_FK], [IsClosed]) REFERENCES [Housing].[HousingSwapRequestStatus] ([housingSwapRequestStatusID], [IsClosed]),
    CONSTRAINT [FK_HSR_Type] FOREIGN KEY ([housingSwapTypeID_FK]) REFERENCES [Housing].[HousingSwapType] ([housingSwapTypeID]),
    CONSTRAINT [UQ_HousingSwapRequest_Resident] UNIQUE NONCLUSTERED ([housingSwapRequestID] ASC, [residentInfoID_FK] ASC)
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSR_OneOpenPerSecondResident]
    ON [Housing].[HousingSwapRequest]([secondResidentInfoID_FK] ASC) WHERE ([IsClosed]=(0) AND [secondResidentInfoID_FK] IS NOT NULL);


GO
CREATE NONCLUSTERED INDEX [IX_HSR_Idara_Status]
    ON [Housing].[HousingSwapRequest]([IdaraID] ASC, [housingSwapRequestStatusID_FK] ASC, [entryDate] ASC);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSR_OneOpenPerResident]
    ON [Housing].[HousingSwapRequest]([residentInfoID_FK] ASC) WHERE ([IsClosed]=(0));

