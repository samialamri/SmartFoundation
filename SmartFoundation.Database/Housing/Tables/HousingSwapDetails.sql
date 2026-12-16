CREATE TABLE [Housing].[HousingSwapDetails] (
    [housingSwapDetailsID]         BIGINT         IDENTITY (1, 1) NOT NULL,
    [housingSwapID_FK]             BIGINT         NOT NULL,
    [housingSwapRequestID_FK]      BIGINT         NULL,
    [residentInfoID_FK]            BIGINT         NOT NULL,
    [fromBuildingDetailsID_FK]     BIGINT         NOT NULL,
    [toBuildingDetailsID_FK]       BIGINT         NOT NULL,
    [rootActionID_FK]              BIGINT         NOT NULL,
    [oldOccupancyActionID_FK]      BIGINT         NOT NULL,
    [financialApprovalActionID_FK] BIGINT         NULL,
    [finalExitActionID_FK]         BIGINT         NULL,
    [newAllocationActionID_FK]     BIGINT         NULL,
    [newOccupancyActionID_FK]      BIGINT         NULL,
    [consentDate]                  DATETIME       NULL,
    [consentReference]             NVARCHAR (200) NULL,
    [IsReleased]                   BIT            NOT NULL,
    [releasedAt]                   DATETIME       NULL,
    [IdaraID]                      INT            NULL,
    [entryDate]                    DATETIME       NULL,
    [entryData]                    NVARCHAR (20)  NULL,
    [hostName]                     NVARCHAR (200) NULL,
    CONSTRAINT [PK_HousingSwapDetails] PRIMARY KEY CLUSTERED ([housingSwapDetailsID] ASC),
    CONSTRAINT [CK_HSD_DifferentBuilding] CHECK ([fromBuildingDetailsID_FK]<>[toBuildingDetailsID_FK]),
    CONSTRAINT [CK_HSD_Released] CHECK ([IsReleased]=(0) AND [releasedAt] IS NULL OR [IsReleased]=(1) AND [releasedAt] IS NOT NULL),
    CONSTRAINT [FK_HSD_Allocation] FOREIGN KEY ([newAllocationActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSD_Exit] FOREIGN KEY ([finalExitActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSD_Financial] FOREIGN KEY ([financialApprovalActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSD_From] FOREIGN KEY ([fromBuildingDetailsID_FK]) REFERENCES [Housing].[BuildingDetails] ([buildingDetailsID]),
    CONSTRAINT [FK_HSD_NewOccupancy] FOREIGN KEY ([newOccupancyActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSD_OldOccupancy] FOREIGN KEY ([oldOccupancyActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSD_RequestResident] FOREIGN KEY ([housingSwapRequestID_FK], [residentInfoID_FK]) REFERENCES [Housing].[HousingSwapRequest] ([housingSwapRequestID], [residentInfoID_FK]),
    CONSTRAINT [FK_HSD_Resident] FOREIGN KEY ([residentInfoID_FK]) REFERENCES [Housing].[ResidentInfo] ([residentInfoID]),
    CONSTRAINT [FK_HSD_Root] FOREIGN KEY ([rootActionID_FK]) REFERENCES [Housing].[BuildingAction] ([buildingActionID]),
    CONSTRAINT [FK_HSD_Swap] FOREIGN KEY ([housingSwapID_FK]) REFERENCES [Housing].[HousingSwap] ([housingSwapID]),
    CONSTRAINT [FK_HSD_To] FOREIGN KEY ([toBuildingDetailsID_FK]) REFERENCES [Housing].[BuildingDetails] ([buildingDetailsID]),
    CONSTRAINT [UQ_HSD_From] UNIQUE NONCLUSTERED ([housingSwapID_FK] ASC, [fromBuildingDetailsID_FK] ASC),
    CONSTRAINT [UQ_HSD_Party] UNIQUE NONCLUSTERED ([housingSwapID_FK] ASC, [residentInfoID_FK] ASC),
    CONSTRAINT [UQ_HSD_To] UNIQUE NONCLUSTERED ([housingSwapID_FK] ASC, [toBuildingDetailsID_FK] ASC)
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSD_OneActiveSwapPerRequest]
    ON [Housing].[HousingSwapDetails]([housingSwapRequestID_FK] ASC) WHERE ([IsReleased]=(0) AND [housingSwapRequestID_FK] IS NOT NULL);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSD_OneActiveSwapPerResident]
    ON [Housing].[HousingSwapDetails]([residentInfoID_FK] ASC) WHERE ([IsReleased]=(0));

