CREATE TABLE [Housing].[HousingSwapMeterRead] (
    [housingSwapMeterReadID]              BIGINT          IDENTITY (1, 1) NOT NULL,
    [housingSwapBuildingReservationID_FK] BIGINT          NOT NULL,
    [meterID_FK]                          BIGINT          NOT NULL,
    [ReadVersion]                         INT             NOT NULL,
    [baselineMeterReadID_FK]              INT             NULL,
    [meterReadValue]                      BIGINT          NOT NULL,
    [dateOfRead]                          DATETIME2 (3)   NOT NULL,
    [exitMeterReadID_FK]                  INT             NULL,
    [occupancyMeterReadID_FK]             INT             NULL,
    [approvedAt]                          DATETIME2 (3)   NULL,
    [approvedBy]                          NVARCHAR (20)   NULL,
    [IsActive]                            BIT             CONSTRAINT [DF_HSMR_Active] DEFAULT ((1)) NOT NULL,
    [canceledAt]                          DATETIME2 (3)   NULL,
    [canceledBy]                          NVARCHAR (20)   NULL,
    [cancelReason]                        NVARCHAR (1000) NULL,
    [IdaraID]                             INT             NOT NULL,
    [entryDate]                           DATETIME2 (3)   CONSTRAINT [DF_HSMR_Date] DEFAULT (sysdatetime()) NOT NULL,
    [entryData]                           NVARCHAR (20)   NOT NULL,
    [hostName]                            NVARCHAR (200)  NULL,
    [rowVersion]                          ROWVERSION      NOT NULL,
    CONSTRAINT [PK_HSMR] PRIMARY KEY CLUSTERED ([housingSwapMeterReadID] ASC),
    CONSTRAINT [CK_HSMR_Active] CHECK ([IsActive]=(1) AND [canceledAt] IS NULL AND [canceledBy] IS NULL OR [IsActive]=(0) AND [canceledAt] IS NOT NULL AND [canceledBy] IS NOT NULL AND [cancelReason] IS NOT NULL),
    CONSTRAINT [CK_HSMR_Approval] CHECK ([approvedAt] IS NULL AND [approvedBy] IS NULL OR [approvedAt] IS NOT NULL AND [approvedBy] IS NOT NULL),
    CONSTRAINT [CK_HSMR_Distinct] CHECK (([exitMeterReadID_FK] IS NULL OR [occupancyMeterReadID_FK] IS NULL OR [exitMeterReadID_FK]<>[occupancyMeterReadID_FK]) AND ([baselineMeterReadID_FK] IS NULL OR [exitMeterReadID_FK] IS NULL OR [baselineMeterReadID_FK]<>[exitMeterReadID_FK]) AND ([baselineMeterReadID_FK] IS NULL OR [occupancyMeterReadID_FK] IS NULL OR [baselineMeterReadID_FK]<>[occupancyMeterReadID_FK])),
    CONSTRAINT [CK_HSMR_Value] CHECK ([ReadVersion]>(0) AND [meterReadValue]>=(0)),
    CONSTRAINT [FK_HSMR_Baseline] FOREIGN KEY ([baselineMeterReadID_FK]) REFERENCES [Housing].[MeterRead] ([meterReadID]),
    CONSTRAINT [FK_HSMR_Exit] FOREIGN KEY ([exitMeterReadID_FK]) REFERENCES [Housing].[MeterRead] ([meterReadID]),
    CONSTRAINT [FK_HSMR_Meter] FOREIGN KEY ([meterID_FK]) REFERENCES [Housing].[Meter] ([meterID]),
    CONSTRAINT [FK_HSMR_Occupancy] FOREIGN KEY ([occupancyMeterReadID_FK]) REFERENCES [Housing].[MeterRead] ([meterReadID]),
    CONSTRAINT [FK_HSMR_Reservation] FOREIGN KEY ([housingSwapBuildingReservationID_FK]) REFERENCES [Housing].[HousingSwapBuildingReservation] ([housingSwapBuildingReservationID]),
    CONSTRAINT [UQ_HSMR_Version] UNIQUE NONCLUSTERED ([housingSwapBuildingReservationID_FK] ASC, [meterID_FK] ASC, [ReadVersion] ASC)
);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSMR_Occupancy]
    ON [Housing].[HousingSwapMeterRead]([occupancyMeterReadID_FK] ASC) WHERE ([occupancyMeterReadID_FK] IS NOT NULL);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSMR_Exit]
    ON [Housing].[HousingSwapMeterRead]([exitMeterReadID_FK] ASC) WHERE ([exitMeterReadID_FK] IS NOT NULL);


GO
CREATE UNIQUE NONCLUSTERED INDEX [UX_HSMR_Active]
    ON [Housing].[HousingSwapMeterRead]([housingSwapBuildingReservationID_FK] ASC, [meterID_FK] ASC) WHERE ([IsActive]=(1));

