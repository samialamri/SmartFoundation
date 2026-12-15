CREATE TABLE [Housing].[HousingSwapBuildingReservation] (
    [housingSwapBuildingReservationID] BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapID_FK]                 BIGINT          NOT NULL,
    [buildingDetailsID_FK]             BIGINT          NOT NULL,
    [reservedAt]                       DATETIME        NOT NULL,
    [IsReleased]                       BIT             NOT NULL,
    [releasedAt]                       DATETIME        NULL,
    [releaseReason]                    NVARCHAR (1000) NULL,
    [IdaraID]                          INT             NULL,
    [entryDate]                        DATETIME        NULL,
    [entryData]                        NVARCHAR (20)   NULL,
    [hostName]                         NVARCHAR (200)  NULL,
    CONSTRAINT [PK_HousingSwapBuildingReservation] PRIMARY KEY CLUSTERED ([housingSwapBuildingReservationID] ASC),
    CONSTRAINT [CK_HSBR_Dates] CHECK ([releasedAt] IS NULL OR [releasedAt]>=[reservedAt]),
    CONSTRAINT [CK_HSBR_Released] CHECK ([IsReleased]=(0) AND [releasedAt] IS NULL OR [IsReleased]=(1) AND [releasedAt] IS NOT NULL),
    CONSTRAINT [FK_HSBR_Building] FOREIGN KEY ([buildingDetailsID_FK]) REFERENCES [Housing].[BuildingDetails] ([buildingDetailsID]),
    CONSTRAINT [FK_HSBR_Swap] FOREIGN KEY ([housingSwapID_FK]) REFERENCES [Housing].[HousingSwap] ([housingSwapID])
);


GO
CREATE NONCLUSTERED INDEX [IX_HSBR_Swap]
    ON [Housing].[HousingSwapBuildingReservation]([housingSwapID_FK] ASC, [IsReleased] ASC);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSBR_OneActiveReservation]
    ON [Housing].[HousingSwapBuildingReservation]([buildingDetailsID_FK] ASC) WHERE ([IsReleased]=(0));

