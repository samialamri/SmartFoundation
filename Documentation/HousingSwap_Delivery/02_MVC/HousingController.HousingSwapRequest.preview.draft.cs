using Microsoft.AspNetCore.Mvc;
using SmartFoundation.UI.ViewModels.SmartForm;
using SmartFoundation.UI.ViewModels.SmartPage;
using SmartFoundation.UI.ViewModels.SmartTable;
using System.Data;
using System.Linq;
using SmartFoundation.Mvc.Services.DataLoad;

namespace SmartFoundation.Mvc.Controllers.Housing
{
    public partial class HousingController : Controller
    {
        public async Task<IActionResult> HousingSwapRequest([FromServices] RequestScopedDataLoadService requestDataLoad)
        {
            // قراءة السيشن والكونتكست
            if (!InitPageContext(out var redirect))
                return redirect!;

            ControllerName = nameof(Housing);
            PageName = "HousingSwapRequest";

            var ddlParameters = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase)
            {
                ["pageName_"] = PageName ?? "HousingSwapRequest"
            };

            if (IdaraId != null)
                ddlParameters["idaraID"] = Convert.ToInt32(IdaraId);

            if (usersId != null)
                ddlParameters["entrydata"] = Convert.ToInt32(usersId);

            if (HostName != null)
                ddlParameters["hostname"] = HostName;

            var pageParameters = new Dictionary<string, object?>(ddlParameters, StringComparer.OrdinalIgnoreCase);

            var rowsList = new List<Dictionary<string, object?>>();
            var dynamicColumns = new List<TableColumn>();

            DataSet ds = await requestDataLoad.GetDataLoadDataSetAsync(pageParameters);

            // تقسيم الداتا سيت للجدول الأول + جداول أخرى
            SplitDataSet(ds);

            // التحقق من الصلاحيات
            if (permissionTable is null || permissionTable.Rows.Count == 0)
            {
                TempData["Error"] = "تم رصد دخول غير مصرح به انت لاتملك صلاحية للوصول الى هذه الصفحة";
                return RedirectToAction("Index", "Home");
            }

            string rowIdField = "ActionID";
            bool canINSERTHOUSINGSWAPREQUEST = false;
            bool canUPDATEHOUSINGSWAPREQUEST = false;
            bool canCANCELHOUSINGSWAPREQUEST = false;
            bool canSUBMITHOUSINGSWAPREQUEST = false;
            bool canReserveSwap = false, canPrepareSwap = false, canExecuteSwap = false, canCancelSwap = false;
            bool canInsertSwapRead = false, canUpdateSwapRead = false, canApproveSwapRead = false;

            // صلاحيات
            foreach (DataRow row in permissionTable.Rows)
            {
                var permissionName = row["permissionTypeName_E"]?.ToString()?.Trim().ToUpper();
                if (permissionName == "INSERTHOUSINGSWAPREQUEST") canINSERTHOUSINGSWAPREQUEST = true;
                if (permissionName == "UPDATEHOUSINGSWAPREQUEST") canUPDATEHOUSINGSWAPREQUEST = true;
                if (permissionName == "CANCELHOUSINGSWAPREQUEST") canCANCELHOUSINGSWAPREQUEST = true;
                if (permissionName == "SUBMITHOUSINGSWAPREQUEST") canSUBMITHOUSINGSWAPREQUEST = true;
                if (permissionName == "RESERVEHOUSINGSWAP") canReserveSwap = true;
                if (permissionName == "PREPAREHOUSINGSWAP") canPrepareSwap = true;
                if (permissionName == "EXECUTEHOUSINGSWAP") canExecuteSwap = true;
                if (permissionName == "CANCELHOUSINGSWAP") canCancelSwap = true;
                if (permissionName == "INSERTHOUSINGSWAPMETERREAD") canInsertSwapRead = true;
                if (permissionName == "UPDATEHOUSINGSWAPMETERREAD") canUpdateSwapRead = true;
                if (permissionName == "APPROVEHOUSINGSWAPMETERREAD") canApproveSwapRead = true;
            }

            if (!canINSERTHOUSINGSWAPREQUEST && !canUPDATEHOUSINGSWAPREQUEST && !canCANCELHOUSINGSWAPREQUEST && !canSUBMITHOUSINGSWAPREQUEST && !canReserveSwap && !canPrepareSwap && !canExecuteSwap && !canCancelSwap && !canInsertSwapRead && !canUpdateSwapRead && !canApproveSwapRead)
            {
                TempData["Error"] = "تم رصد دخول غير مصرح به انت لاتملك صلاحية للوصول الى هذه الصفحة";
                return RedirectToAction("Index", "Home");
            }

            if (dt1 == null || dt2 == null || dt3 == null)
            {
                TempData["Error"] = "تعذر تحميل بيانات تبديل السكن";
                return RedirectToAction("Index", "Home");
            }

            // عناوين الأعمدة بالعربي
            var headerMap = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            {
                ["ActionID"] = "رقم الطلب",
                ["fullname"] = "اسم المستفيد",
                ["NationalID"] = "رقم الهوية",
                ["GeneralNo"] = "الرقم العام",
                ["buildingDetailsNo"] = "رقم المنزل الحالي",
                ["secondFullname"] = "اسم الساكن الثاني",
                ["secondNationalID"] = "هوية الساكن الثاني",
                ["secondGeneralNo"] = "الرقم العام للساكن الثاني",
                ["secondBuildingDetailsNo"] = "منزل الساكن الثاني",
                ["consentReference"] = "مرجع الموافقة المشتركة",
                ["consentDate"] = "تاريخ الموافقة المشتركة",
                ["housingSwapTypeName_A"] = "نوع التبديل",
                ["housingSwapRequestStatusName_A"] = "حالة الطلب",
                ["requestedBedrooms"] = "غرف النوم المطلوبة",
                ["requestedPreferences"] = "الرغبات",
                ["requestReason"] = "سبب التبديل",
                ["decisionNumber"] = "رقم القرار",
                ["decisionDate"] = "تاريخ القرار",
                ["closeReason"] = "سبب الإغلاق",
                ["entryDate"] = "تاريخ تسجيل الطلب",
                ["approvedAt"] = "تاريخ الاعتماد",
                ["closedAt"] = "تاريخ الإغلاق",
            };

            // الأعمدة
            foreach (DataColumn c in dt1.Columns)
            {
                string colType = "text";
                var t = c.DataType;
                if (t == typeof(bool)) colType = "bool";
                else if (t == typeof(DateTime)) colType = "date";
                else if (t == typeof(byte) || t == typeof(short) || t == typeof(int) || t == typeof(long)
                         || t == typeof(float) || t == typeof(double) || t == typeof(decimal))
                    colType = "number";

                if (new[] { "NationalID", "GeneralNo", "secondNationalID", "secondGeneralNo" }.Contains(c.ColumnName, StringComparer.OrdinalIgnoreCase)) colType = "text";

                dynamicColumns.Add(new TableColumn
                {
                    Field = c.ColumnName,
                    Label = headerMap.TryGetValue(c.ColumnName, out var label) ? label : c.ColumnName,
                    Type = colType,
                    Sortable = true,
                    Visible = headerMap.ContainsKey(c.ColumnName),
                    ShowInModal = headerMap.ContainsKey(c.ColumnName),
                    ShowInExport = false
                });
            }

            // الصفوف
            foreach (DataRow r in dt1.Rows)
            {
                var dict = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
                foreach (DataColumn c in dt1.Columns)
                {
                    var val = r[c];
                    dict[c.ColumnName] = val == DBNull.Value ? null : val;
                }

                object? Get(string key) => dict.TryGetValue(key, out var v) ? v : null;
                dict["p01"] = Get("ActionID");
                dict["p15"] = Get("fullname");
                dict["p19"] = Get("buildingDetailsNo");
                dict["p05"] = Get("housingSwapTypeID_FK");
                dict["p08"] = Get("requestedBedrooms");
                dict["p09"] = Get("requestedPreferences");
                dict["p10"] = Get("requestReason");
                dict["p24"] = Get("RowVersionToken");
                dict["p25"] = Get("secondRootActionID_FK");
                dict["p26"] = Get("consentReference");
                dict["p27"] = Get("consentDate");
                dict["p28"] = Get("secondFullname");
                dict["p29"] = Get("secondBuildingDetailsNo");
                rowsList.Add(dict);
            }

            var eligibleRowsList = new List<Dictionary<string, object?>>();
            var eligibleDynamicColumns = new List<TableColumn>();

            // عناوين الأعمدة بالعربي
            var eligibleHeaderMap = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            {
                ["fullname"] = "اسم المستفيد",
                ["NationalID"] = "رقم الهوية",
                ["buildingDetailsNo"] = "رقم المنزل الحالي",
                ["GeneralNo"] = "الرقم العام",
                ["OccupentDate"] = "تاريخ التسكين",
            };

            // الأعمدة
            foreach (DataColumn c in dt2.Columns)
            {
                string colType = "text";
                var t = c.DataType;
                if (t == typeof(bool)) colType = "bool";
                else if (t == typeof(DateTime)) colType = "date";
                else if (t == typeof(byte) || t == typeof(short) || t == typeof(int) || t == typeof(long)
                         || t == typeof(float) || t == typeof(double) || t == typeof(decimal))
                    colType = "number";

                if (new[] { "NationalID", "GeneralNo" }.Contains(c.ColumnName, StringComparer.OrdinalIgnoreCase)) colType = "text";

                eligibleDynamicColumns.Add(new TableColumn
                {
                    Field = c.ColumnName,
                    Label = eligibleHeaderMap.TryGetValue(c.ColumnName, out var label) ? label : c.ColumnName,
                    Type = colType,
                    Sortable = true,
                    Visible = eligibleHeaderMap.ContainsKey(c.ColumnName),
                    ShowInModal = eligibleHeaderMap.ContainsKey(c.ColumnName),
                    ShowInExport = false
                });
            }

            // الصفوف
            foreach (DataRow r in dt2.Rows)
            {
                var dict = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
                foreach (DataColumn c in dt2.Columns)
                {
                    var val = r[c];
                    dict[c.ColumnName] = val == DBNull.Value ? null : val;
                }

                object? Get(string key) => dict.TryGetValue(key, out var v) ? v : null;
                dict["p01"] = Get("ActionID");
                dict["p15"] = Get("fullname");
                dict["p19"] = Get("buildingDetailsNo");
                dict["p02"] = Get("residentInfoID");
                dict["p21"] = Get("LastActionID");
                eligibleRowsList.Add(dict);
            }

            // DDLValues
            List<OptionItem> typeOptions = new();
            foreach (DataRow r in dt3.Rows)
            {
                typeOptions.Add(new OptionItem
                {
                    Value = r["housingSwapTypeID"].ToString() ?? "",
                    Text = r["housingSwapTypeName_A"].ToString() ?? ""
                });
            }

            // الطرف الثاني: الساكنون المؤهلون من DataSet 2.
            List<OptionItem> secondResidentOptions = new();
            foreach (DataRow r in dt2.Rows)
            {
                secondResidentOptions.Add(new OptionItem
                {
                    Value = r["ActionID"].ToString() ?? "",
                    Text = $"{r["fullname"]} - الهوية: {r["NationalID"]} - الرقم العام: {r["GeneralNo"]} - المنزل: {r["buildingDetailsNo"]}"
                });
            }

            // عند تعديل الطلب، الطرف المحجوز لهذا الطلب لا يظهر في قائمة المؤهلين العامة.
            List<OptionItem> secondResidentUpdateOptions = new(secondResidentOptions);
            foreach (DataRow r in dt1.Rows)
            {
                if (r["housingSwapRequestStatusID_FK"].ToString() != "1" || r["secondRootActionID_FK"] == DBNull.Value)
                    continue;
                string secondRoot = r["secondRootActionID_FK"].ToString() ?? "";
                if (!secondResidentUpdateOptions.Any(o => o.Value == secondRoot))
                {
                    secondResidentUpdateOptions.Add(new OptionItem
                    {
                        Value = secondRoot,
                        Text = $"{r["secondFullname"]} - الهوية: {r["secondNationalID"]} - الرقم العام: {r["secondGeneralNo"]} - المنزل: {r["secondBuildingDetailsNo"]} (الطرف الحالي للطلب {r["ActionID"]})"
                    });
                }
            }

            var currentUrl = Request.Path + Request.QueryString;

            var InsertFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "INSERTHOUSINGSWAPREQUEST" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p02", Type = "hidden" },
                new FieldConfig { Name = "p21", Type = "hidden" },
                new FieldConfig
                {
                    Name = "p05",
                    Label = "نوع التبديل",
                    Type = "select",
                    Options = typeOptions,
                    Required = true,
                    ColCss = "6",
                    ShowFieldsWhen = new Dictionary<string, List<string>>
                    {
                        ["1"] = new() { "p08", "p09", "p10" },
                        ["2"] = new() { "p25", "p26", "p27", "p10" }
                    }
                },
                new FieldConfig { Name = "p25", Label = "الساكن الثاني (للتبديل بين ساكنين فقط)", Type = "select", Select2 = true, Options = secondResidentOptions, ColCss = "12" },
                new FieldConfig { Name = "p26", Label = "مرجع الموافقة المشتركة (للطرفين)", Type = "text", MaxLength = 200, ColCss = "6" },
                new FieldConfig { Name = "p27", Label = "تاريخ الموافقة المشتركة", Type = "date", Calendar = "gregorian", MaxDateStr = DateTime.Today.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture), ColCss = "6" },
                new FieldConfig { Name = "p08", Label = "عدد غرف النوم المطلوب", Type = "text", IsNumericOnly = true, InputPattern = @"^[1-9][0-9]*$", MaxLength = 10, ColCss = "6" },
                new FieldConfig { Name = "p09", Label = "الرغبات (الموقع، الدور وغيرها)", Type = "textarea", MaxLength = 1000, ColCss = "12" },
                new FieldConfig { Name = "p10", Label = "سبب طلب التبديل", Type = "textarea", MaxLength = 1000, ColCss = "12" },
            };

            var UpdateFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "UPDATEHOUSINGSWAPREQUEST" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig
                {
                    Name = "p05",
                    Label = "نوع التبديل",
                    Type = "select",
                    Options = typeOptions,
                    Required = true,
                    ColCss = "6",
                    ShowFieldsWhen = new Dictionary<string, List<string>>
                    {
                        ["1"] = new() { "p08", "p09", "p10" },
                        ["2"] = new() { "p25", "p26", "p27", "p10" }
                    }
                },
                new FieldConfig { Name = "p25", Label = "الساكن الثاني (للتبديل بين ساكنين فقط)", Type = "select", Select2 = true, Options = secondResidentUpdateOptions, ColCss = "12" },
                new FieldConfig { Name = "p26", Label = "مرجع الموافقة المشتركة (للطرفين)", Type = "text", MaxLength = 200, ColCss = "6" },
                new FieldConfig { Name = "p27", Label = "تاريخ الموافقة المشتركة", Type = "date", Calendar = "gregorian", MaxDateStr = DateTime.Today.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture), ColCss = "6" },
                new FieldConfig { Name = "p08", Label = "عدد غرف النوم المطلوب", Type = "text", IsNumericOnly = true, InputPattern = @"^[1-9][0-9]*$", MaxLength = 10, ColCss = "6" },
                new FieldConfig { Name = "p09", Label = "الرغبات (الموقع، الدور وغيرها)", Type = "textarea", MaxLength = 1000, ColCss = "12" },
                new FieldConfig { Name = "p10", Label = "سبب طلب التبديل", Type = "textarea", MaxLength = 1000, ColCss = "12" },
            };

            var CancelFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "CANCELHOUSINGSWAPREQUEST" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p28", Label = "اسم الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p29", Label = "منزل الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p26", Label = "مرجع الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p27", Label = "تاريخ الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p23", Label = "سبب الإلغاء", Type = "textarea", ColCss = "12", Required = true, MaxLength = 1000 },
            };

            var SubmitFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "SUBMITHOUSINGSWAPREQUEST" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p28", Label = "اسم الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p29", Label = "منزل الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p26", Label = "مرجع الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p27", Label = "تاريخ الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p23", Label = "ملاحظات", Type = "textarea", ColCss = "12", Required = false, MaxLength = 1000 },
            };

            var dsModel = new SmartTableDsModel
            {
                PageTitle = "طلبات وإجراءات تبديل السكن",
                PanelTitle = "طلبات تبديل السكن",
                TabelLabel = "طلبات تبديل السكن",
                Columns = dynamicColumns,
                Rows = rowsList,
                RowIdField = rowIdField,
                StorageKey = "HousingSwapRequests",
                PageSize = 10,
                PageSizes = new List<int> { 10, 25, 50, 200 },
                QuickSearchFields = dynamicColumns.Where(c => c.Visible).Select(c => c.Field).ToList(),
                Searchable = true,
                AllowExport = false,
                ShowPageSizeSelector = true,
                EnableCellCopy = true,
                RenderMode = SmartTableRenderMode.Tab,
                RenderAsTab = true,
                TabGroupKey = "HousingSwap",
                TabKey = "HousingSwapRequests",
                TabLabel = "طلبات تبديل السكن",
                TabDefaultActive = true,
                TabOrder = 1,
                ShowTabCount = true,
                Toolbar = new TableToolbarConfig
                {
                    ShowRefresh = false,
                    ShowColumns = true,
                    ShowExportCsv = false,
                    ShowExportExcel = false,
                    ShowPrint = false,
                    ShowPrint1 = false,
                    ShowPrint2 = false,
                    ShowPrint3 = false,
                    ShowBulkDelete = false,
                    ShowEdit = canUPDATEHOUSINGSWAPREQUEST,
                    ShowEdit1 = canSUBMITHOUSINGSWAPREQUEST,
                    ShowDelete = canCANCELHOUSINGSWAPREQUEST,
                    Edit = new TableAction
                    {
                        Label = "تعديل الطلب",
                        Icon = "fa-solid fa-pen",
                        Color = "info",
                        IsEdit = true,
                        OpenModal = true,
                        ModalTitle = "تعديل الطلب",
                        OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                        OpenForm = new FormConfig
                        {
                            FormId = "HousingSwapUpdateFields",
                            Title = "تعديل الطلب",
                            Method = "post",
                            ActionUrl = "/crud/update",
                            SubmitText = "تعديل الطلب",
                            CancelText = "إلغاء",
                            Fields = UpdateFields
                        },
                        RequireSelection = true,
                        MinSelection = 1,
                        MaxSelection = 1,
                        Guards = new TableActionGuards
                        {
                            AppliesTo = "any",
                            DisableWhenAny = new List<TableActionRule>
                            {
                                new TableActionRule
                                {
                                    Field = "housingSwapRequestStatusID_FK",
                                    Op = "notin",
                                    Value = "1",
                                    Message = "لا يمكن تنفيذ العملية في الحالة الحالية",
                                    Priority = 3
                                }
                            }
                        }
                    },
                    Edit1 = new TableAction
                    {
                        Label = "رفع الطلب للاعتماد",
                        Icon = "fa-solid fa-paper-plane",
                        Color = "success",
                        IsEdit = true,
                        OpenModal = true,
                        ModalTitle = "رفع الطلب للاعتماد",
                        OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                        OpenForm = new FormConfig
                        {
                            FormId = "HousingSwapSubmitFields",
                            Title = "رفع الطلب للاعتماد",
                            Method = "post",
                            ActionUrl = "/crud/update",
                            SubmitText = "رفع الطلب للاعتماد",
                            CancelText = "إلغاء",
                            Fields = SubmitFields
                        },
                        RequireSelection = true,
                        MinSelection = 1,
                        MaxSelection = 1,
                        Guards = new TableActionGuards
                        {
                            AppliesTo = "any",
                            DisableWhenAny = new List<TableActionRule>
                            {
                                new TableActionRule
                                {
                                    Field = "housingSwapRequestStatusID_FK",
                                    Op = "notin",
                                    Value = "1",
                                    Message = "لا يمكن تنفيذ العملية في الحالة الحالية",
                                    Priority = 3
                                }
                            }
                        }
                    },
                    Delete = new TableAction
                    {
                        Label = "إلغاء الطلب",
                        Icon = "fa-solid fa-ban",
                        Color = "danger",
                        IsEdit = true,
                        OpenModal = true,
                        ModalTitle = "إلغاء الطلب",
                        OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                        OpenForm = new FormConfig
                        {
                            FormId = "HousingSwapCancelFields",
                            Title = "إلغاء الطلب",
                            Method = "post",
                            ActionUrl = "/crud/update",
                            SubmitText = "إلغاء الطلب",
                            CancelText = "إلغاء",
                            Fields = CancelFields
                        },
                        RequireSelection = true,
                        MinSelection = 1,
                        MaxSelection = 1,
                        Guards = new TableActionGuards
                        {
                            AppliesTo = "any",
                            DisableWhenAny = new List<TableActionRule>
                            {
                                new TableActionRule
                                {
                                    Field = "housingSwapRequestStatusID_FK",
                                    Op = "notin",
                                    Value = "1,2,3,4",
                                    Message = "لا يمكن تنفيذ العملية في الحالة الحالية",
                                    Priority = 3
                                }
                            }
                        }
                    },
                }
            };

            var eligibleDsModel = new SmartTableDsModel
            {
                PageTitle = "طلبات وإجراءات تبديل السكن",
                PanelTitle = "الساكنون المؤهلون للتسجيل",
                TabelLabel = "الساكنون المؤهلون للتسجيل",
                Columns = eligibleDynamicColumns,
                Rows = eligibleRowsList,
                RowIdField = rowIdField,
                StorageKey = "HousingSwapEligibleOccupants",
                PageSize = 10,
                PageSizes = new List<int> { 10, 25, 50, 200 },
                QuickSearchFields = eligibleDynamicColumns.Where(c => c.Visible).Select(c => c.Field).ToList(),
                Searchable = true,
                AllowExport = false,
                ShowPageSizeSelector = true,
                EnableCellCopy = true,
                RenderMode = SmartTableRenderMode.Tab,
                RenderAsTab = true,
                TabGroupKey = "HousingSwap",
                TabKey = "HousingSwapEligibleOccupants",
                TabLabel = "الساكنون المؤهلون للتسجيل",
                TabDefaultActive = false,
                TabOrder = 2,
                ShowTabCount = true,
                Toolbar = new TableToolbarConfig
                {
                    ShowRefresh = false,
                    ShowColumns = true,
                    ShowExportCsv = false,
                    ShowExportExcel = false,
                    ShowPrint = false,
                    ShowPrint1 = false,
                    ShowPrint2 = false,
                    ShowPrint3 = false,
                    ShowBulkDelete = false,
                    ShowEdit = canINSERTHOUSINGSWAPREQUEST,
                    Edit = new TableAction
                    {
                        Label = "تسجيل طلب تبديل السكن",
                        Icon = "fa-solid fa-plus",
                        Color = "success",
                        IsEdit = true,
                        OpenModal = true,
                        ModalTitle = "تسجيل طلب تبديل السكن",
                        OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                        OpenForm = new FormConfig
                        {
                            FormId = "HousingSwapInsertFields",
                            Title = "تسجيل طلب تبديل السكن",
                            Method = "post",
                            ActionUrl = "/crud/insert",
                            SubmitText = "تسجيل طلب تبديل السكن",
                            CancelText = "إلغاء",
                            Fields = InsertFields
                        },
                        RequireSelection = true,
                        MinSelection = 1,
                        MaxSelection = 1,
                        Guards = new TableActionGuards
                        {
                            AppliesTo = "any",
                            DisableWhenAny = new List<TableActionRule>
                            {
                                new TableActionRule
                                {
                                    Field = "LastActionTypeID",
                                    Op = "notin",
                                    Value = "2",
                                    Message = "لا يمكن تنفيذ العملية في الحالة الحالية",
                                    Priority = 3
                                }
                            }
                        }
                    },
                }
            };

            // Operational read-only preview. Never enable mutation based solely on dataset flags.
            bool meterAccess = canInsertSwapRead || canUpdateSwapRead || canApproveSwapRead;
            bool operationalAccess = canReserveSwap || canPrepareSwap || canExecuteSwap || canCancelSwap || meterAccess;
            bool HasColumns(DataTable? table, params string[] names) =>
                table != null && names.All(name => table.Columns.Contains(name));

            bool operationalContract = operationalAccess && (ds.Tables.Count == 9 || ds.Tables.Count == 10)
                && HasColumns(dt4, "ActionID", "housingSwapID", "housingSwapStatusName_A", "PartyCount", "PreparedCount", "ReservedCount")
                && HasColumns(dt5, "buildingDetailsID", "buildingDetailsNo")
                && HasColumns(dt6, "ActionID", "housingSwapDetailsID", "waitingClassName_A", "PreparationStatus")
                && HasColumns(dt7, "ActionID", "housingSwapBuildingReservationID", "RequiredMeterCount", "ApprovedMeterCount")
                && HasColumns(dt8, "ActionID", "housingSwapDetailsID", "DebtGroups", "SurplusGroups", "InvalidGroups");

            SmartTableDsModel Preview(DataTable source, string key, string title, int order,
                string rowKey, Dictionary<string, string> allowed)
            {
                var columns = new List<TableColumn>();
                foreach (var field in allowed)
                {
                    if (!source.Columns.Contains(field.Key)) continue;
                    var type = source.Columns[field.Key]!.DataType;
                    columns.Add(new TableColumn {
                        Field = field.Key, Label = field.Value,
                        Type = type == typeof(DateTime) ? "date" : type == typeof(bool) ? "bool" :
                            type == typeof(int) || type == typeof(long) || type == typeof(decimal) ? "number" : "text",
                        Visible = true, Sortable = true, ShowInModal = true, ShowInExport = false
                    });
                }
                var rows = new List<Dictionary<string, object?>>();
                foreach (DataRow row in source.Rows)
                {
                    var values = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
                    foreach (var column in columns)
                        values[column.Field] = row.IsNull(column.Field) ? null : row[column.Field];
                    values[rowKey] = row.IsNull(rowKey) ? null : row[rowKey];
                    rows.Add(values);
                }
                return new SmartTableDsModel {
                    PageTitle = title, PanelTitle = title, TabelLabel = title,
                    Columns = columns, Rows = rows, RowIdField = rowKey,
                    StorageKey = key, PageSize = 10, PageSizes = new List<int> { 10, 25, 50 },
                    QuickSearchFields = columns.Select(x => x.Field).ToList(), Searchable = true,
                    AllowExport = false, ShowPageSizeSelector = true, EnableCellCopy = false,
                    RenderMode = SmartTableRenderMode.Tab, RenderAsTab = true,
                    TabGroupKey = "HousingSwap", TabKey = key, TabLabel = title, TabOrder = order,
                    TabDefaultActive = false, ShowTabCount = true,
                    Toolbar = new TableToolbarConfig {
                        ShowRefresh = false, ShowExportCsv = false, ShowExportExcel = false,
                        ShowPrint = false, ShowPrint1 = false, ShowPrint2 = false, ShowPrint3 = false,
                        ShowBulkDelete = false, ShowColumns = true
                    }
                };
            }

            // نماذج الحجز: نفس نمط SmartForm وTableAction المستخدم في صفحة الطلب الأصلية.
            // لا تربط الأزرار بالـ Toolbar قبل اعتماد SQL واختبار النقل.
            List<OptionItem> vacantBuildingOptions = new();
            if (operationalContract && canReserveSwap)
            {
                foreach (DataRow r in dt5!.Rows)
                {
                    vacantBuildingOptions.Add(new OptionItem
                    {
                        Value = r["buildingDetailsID"].ToString() ?? "",
                        Text = r["buildingDetailsNo"].ToString() ?? ""
                    });
                }
            }

            var ReserveVacantFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "RESERVEHOUSINGSWAP" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p30", Label = "المنزل الشاغر المطلوب", Type = "select", Options = vacantBuildingOptions, Select2 = true, Required = true, ColCss = "12" },
                new FieldConfig { Name = "p23", Label = "ملاحظات", Type = "textarea", ColCss = "12", MaxLength = 1000 },
            };

            var ReserveExchangeFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "RESERVEHOUSINGSWAP" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p28", Label = "اسم الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p29", Label = "منزل الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p23", Label = "ملاحظات", Type = "textarea", ColCss = "12", MaxLength = 1000 },
            };

            // The following candidate actions are intentionally not registered on the toolbar.
            var ReserveVacantAction = new TableAction
            {
                Label = "حجز منزل شاغر",
                Icon = "fa-solid fa-home",
                Color = "success",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "حجز منزل شاغر",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapReserveVacantFields",
                    Title = "حجز منزل شاغر",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "حجز المنزل",
                    CancelText = "إلغاء",
                    Fields = ReserveVacantFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "housingSwapRequestStatusID_FK", Op = "notin", Value = "3", Message = "يجب اعتماد الطلب أولا", Priority = 3 },
                        new TableActionRule { Field = "housingSwapTypeID_FK", Op = "notin", Value = "1", Message = "الطلب ليس تبديلا إلى منزل شاغر", Priority = 3 }
                    }
                }
            };

            var ReserveExchangeAction = new TableAction
            {
                Label = "حجز منزلي التبديل",
                Icon = "fa-solid fa-right-left",
                Color = "success",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "حجز منزلي التبديل",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapReserveExchangeFields",
                    Title = "حجز منزلي التبديل",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "حجز المنزلين",
                    CancelText = "إلغاء",
                    Fields = ReserveExchangeFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "housingSwapRequestStatusID_FK", Op = "notin", Value = "3", Message = "يجب اعتماد الطلب أولا", Priority = 3 },
                        new TableActionRule { Field = "housingSwapTypeID_FK", Op = "notin", Value = "2", Message = "الطلب ليس تبديلا بين ساكنين", Priority = 3 }
                    }
                }
            };

            // ربط نسختي السجل من مصدر البيانات، وليس من قيم يرسلها المستخدم.
            // لا تُعتبر مؤشرات العرض بديلاً عن تحقق الإجراءات المخزنة.
            if (operationalContract && HasColumns(dt4, "SwapRowVersionToken", "CanRequestCancel", "CanPrepare", "IsClosed", "housingSwapStatusID_FK"))
            {
                var swapStateByRequest = dt4!.AsEnumerable()
                    .Where(r => !r.IsNull("ActionID"))
                    .GroupBy(r => r["ActionID"].ToString() ?? "")
                    .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.Ordinal);
                foreach (var dict in rowsList)
                {
                    dict["p31"] = null;
                    dict["SwapCanCancel"] = "0";
                    dict["SwapCanPrepare"] = "0";
                    dict["SwapCanExecute"] = "0";
                    dict["SwapStatusID"] = null;
                    if (!dict.TryGetValue("ActionID", out var requestId) || requestId == null ||
                        !swapStateByRequest.TryGetValue(requestId.ToString() ?? "", out var states) || states.Count != 1)
                        continue;
                    var state = states[0];
                    if (!dict.TryGetValue("housingSwapRequestStatusID_FK", out var requestStatus) ||
                        requestStatus?.ToString() != "5" ||
                        !dict.TryGetValue("IsClosed", out var requestClosed) || requestClosed is not bool closed || closed ||
                        state["IsClosed"] is not bool swapClosed || swapClosed)
                        continue;
                    var token = state["SwapRowVersionToken"]?.ToString();
                    if (string.IsNullOrEmpty(token) || !System.Text.RegularExpressions.Regex.IsMatch(token, @"\A0x[0-9a-fA-F]{16}\z"))
                        continue;
                    if (!dict.TryGetValue("p24", out var requestToken) || requestToken == null ||
                        !System.Text.RegularExpressions.Regex.IsMatch(requestToken.ToString() ?? "", @"\A0x[0-9a-fA-F]{16}\z"))
                        continue;
                    dict["p31"] = token;
                    dict["SwapStatusID"] = state["housingSwapStatusID_FK"].ToString();
                    dict["SwapCanCancel"] = canCancelSwap && state["CanRequestCancel"] is bool cancel && cancel ? "1" : "0";
                    dict["SwapCanPrepare"] = canPrepareSwap && state["CanPrepare"] is bool prepare && prepare ? "1" : "0";
                }
            }

            var CancelSwapFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "CANCELHOUSINGSWAP" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p31", Type = "hidden" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p23", Label = "سبب إلغاء عملية التبديل", Type = "textarea", ColCss = "12", Required = true, MaxLength = 1000 },
            };

            var PrepareSwapFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "PREPAREHOUSINGSWAP" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = rowIdField, Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden", MirrorName = "ActionID" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p31", Type = "hidden" },
                new FieldConfig { Name = "p15", Label = "اسم المستفيد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p19", Label = "رقم المنزل الحالي", Type = "text", ColCss = "6", Readonly = true },
                // تاريخ القطع مسودة عقد بيانات فقط؛ لا يفعل قبل اعتماد مصدر التاريخ.
                new FieldConfig { Name = "p32", Label = "تاريخ القطع المالي", Type = "date", Calendar = "gregorian", ColCss = "6", Required = true, MaxDateStr = DateTime.Today.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture) },
            };

            var CancelSwapAction = new TableAction
            {
                Label = "إلغاء عملية التبديل",
                Icon = "fa-solid fa-ban",
                Color = "danger",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "إلغاء عملية التبديل",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapCancelOperationFields",
                    Title = "إلغاء عملية التبديل",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "إلغاء التبديل",
                    CancelText = "رجوع",
                    Fields = CancelSwapFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "housingSwapRequestStatusID_FK", Op = "notin", Value = "5", Message = "الطلب ليس قيد التبديل", Priority = 3 },
                        new TableActionRule { Field = "SwapStatusID", Op = "notin", Value = "1,2", Message = "حالة التبديل لا تسمح بالإلغاء", Priority = 3 },
                        new TableActionRule { Field = "SwapCanCancel", Op = "notin", Value = "1", Message = "لا يمكن إلغاء العملية", Priority = 3 }
                    }
                }
            };

            var PrepareSwapAction = new TableAction
            {
                Label = "التحضير المالي",
                Icon = "fa-solid fa-calculator",
                Color = "info",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "التحضير المالي للتبديل",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapPrepareFinancialFields",
                    Title = "التحضير المالي للتبديل",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "تحضير مالي",
                    CancelText = "إلغاء",
                    Fields = PrepareSwapFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "housingSwapRequestStatusID_FK", Op = "notin", Value = "5", Message = "الطلب ليس قيد التبديل", Priority = 3 },
                        new TableActionRule { Field = "SwapStatusID", Op = "notin", Value = "1", Message = "يجب حجز المنازل أولا", Priority = 3 },
                        new TableActionRule { Field = "SwapCanPrepare", Op = "notin", Value = "1", Message = "التحضير المالي غير متاح حاليا", Priority = 3 }
                    }
                }
            };
            // لا يتم تسجيل النموذجين في Toolbar حتى اكتمال اختبارات SQL والواجهة.

            // تفاصيل عدادات التبديل: DataSet 9، مع نفس نمط SmartTable وSmartForm.
            bool meterContract = operationalContract && meterAccess && ds.Tables.Count == 10
                && HasColumns(dt9, "MeterRowID", "ActionID", "housingSwapBuildingReservationID", "meterID",
                    "buildingDetailsNo", "meterNo", "meterTypeName_A", "meterMaxRead",
                    "BaselineReadValue", "meterReadValue", "dateOfRead", "approvedAt", "ReadStatus",
                    "RowVersionToken", "SwapRowVersionToken", "MeterReadRowVersionToken",
                    "CanInsertRead", "CanUpdateRead", "CanApproveRead");
            SmartTableDsModel? meterDsModel = null;
            if (meterContract)
            {
                meterDsModel = Preview(dt9!, "HousingSwapMeterDetails", "قراءات عدادات التبديل", 8, "MeterRowID",
                    new() { ["ActionID"]="رقم الطلب", ["buildingDetailsNo"]="رقم المنزل",
                        ["meterNo"]="رقم العداد", ["meterTypeName_A"]="نوع العداد", ["meterMaxRead"]="الحد الأعلى",
                        ["BaselineReadValue"]="آخر قراءة مرجعية", ["meterReadValue"]="قراءة التبديل",
                        ["dateOfRead"]="تاريخ القراءة", ["approvedAt"]="تاريخ الاعتماد", ["ReadStatus"]="الحالة" });

                // Map by composite row identifier, never by meter alone or row index.
                var meterRows = dt9!.AsEnumerable().GroupBy(r => r["MeterRowID"].ToString() ?? "")
                    .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.Ordinal);
                foreach (var dict in meterDsModel.Rows)
                {
                    dict["CanInsertRead"] = "0";
                    dict["CanUpdateRead"] = "0";
                    dict["CanApproveRead"] = "0";
                    if (!dict.TryGetValue("MeterRowID", out var key) || key == null ||
                        !meterRows.TryGetValue(key.ToString() ?? "", out var matches) || matches.Count != 1)
                        continue;
                    var row = matches[0];
                    object? GetMeter(string name) => row.IsNull(name) ? null : row[name];
                    dict["p01"] = GetMeter("ActionID");
                    dict["p24"] = GetMeter("RowVersionToken");
                    dict["p31"] = GetMeter("SwapRowVersionToken");
                    dict["p35"] = GetMeter("housingSwapBuildingReservationID");
                    dict["p36"] = GetMeter("meterID");
                    dict["p38"] = GetMeter("MeterReadRowVersionToken");
                    dict["p19"] = GetMeter("buildingDetailsNo");
                    dict["p39"] = GetMeter("meterNo");
                    dict["p40"] = GetMeter("BaselineReadValue");
                    dict["p41"] = GetMeter("meterReadValue");
                    dict["p42"] = GetMeter("meterMaxRead");
                    // Fail closed: only enable candidate forms after deployment QA.
                }
            }

            var InsertSwapMeterFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "INSERTHOUSINGSWAPMETERREAD" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = "MeterRowID", Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p31", Type = "hidden" },
                new FieldConfig { Name = "p35", Type = "hidden" },
                new FieldConfig { Name = "p36", Type = "hidden" },
                new FieldConfig { Name = "p19", Label = "رقم المنزل", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p39", Label = "رقم العداد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p40", Label = "آخر قراءة مرجعية", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p42", Label = "الحد الأعلى للعداد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p37", Label = "القراءة الجديدة", Type = "text", ColCss = "6", IsNumericOnly = true, InputPattern = @"^[0-9]+$", MaxLength = 19, Required = true },
            };

            var InsertSwapMeterAction = new TableAction
            {
                Label = "تسجيل قراءة العداد",
                Icon = "fa-solid fa-plus",
                Color = "success",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "تسجيل قراءة العداد",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapInsertMeterFields",
                    Title = "تسجيل قراءة العداد",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "تسجيل قراءة العداد",
                    CancelText = "إلغاء",
                    Fields = InsertSwapMeterFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "CanInsertRead", Op = "notin", Value = "1", Message = "الإجراء غير متاح حاليا", Priority = 3 }
                    }
                }
            };

            var UpdateSwapMeterFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "UPDATEHOUSINGSWAPMETERREAD" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = "MeterRowID", Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p31", Type = "hidden" },
                new FieldConfig { Name = "p35", Type = "hidden" },
                new FieldConfig { Name = "p36", Type = "hidden" },
                new FieldConfig { Name = "p38", Type = "hidden" },
                new FieldConfig { Name = "p19", Label = "رقم المنزل", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p39", Label = "رقم العداد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p40", Label = "آخر قراءة مرجعية", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p42", Label = "الحد الأعلى للعداد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p41", Label = "القراءة المسجلة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p37", Label = "القراءة الجديدة", Type = "text", ColCss = "6", IsNumericOnly = true, InputPattern = @"^[0-9]+$", MaxLength = 19, Required = true },
                new FieldConfig { Name = "p23", Label = "سبب التعديل", Type = "textarea", ColCss = "12", Required = true, MaxLength = 1000 },
            };

            var UpdateSwapMeterAction = new TableAction
            {
                Label = "تعديل قراءة العداد",
                Icon = "fa-solid fa-pen",
                Color = "info",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "تعديل قراءة العداد",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapUpdateMeterFields",
                    Title = "تعديل قراءة العداد",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "تعديل قراءة العداد",
                    CancelText = "إلغاء",
                    Fields = UpdateSwapMeterFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "CanUpdateRead", Op = "notin", Value = "1", Message = "الإجراء غير متاح حاليا", Priority = 3 }
                    }
                }
            };

            var ApproveSwapMeterFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "APPROVEHOUSINGSWAPMETERREAD" },
                new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                new FieldConfig { Name = "MeterRowID", Type = "hidden" },
                new FieldConfig { Name = "p01", Type = "hidden" },
                new FieldConfig { Name = "p24", Type = "hidden" },
                new FieldConfig { Name = "p31", Type = "hidden" },
                new FieldConfig { Name = "p35", Type = "hidden" },
                new FieldConfig { Name = "p36", Type = "hidden" },
                new FieldConfig { Name = "p38", Type = "hidden" },
                new FieldConfig { Name = "p19", Label = "رقم المنزل", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p39", Label = "رقم العداد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p40", Label = "آخر قراءة مرجعية", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p42", Label = "الحد الأعلى للعداد", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p41", Label = "القراءة المسجلة", Type = "text", ColCss = "6", Readonly = true },
            };

            var ApproveSwapMeterAction = new TableAction
            {
                Label = "اعتماد قراءة العداد",
                Icon = "fa-solid fa-check",
                Color = "success",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "اعتماد قراءة العداد",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = "HousingSwapApproveMeterFields",
                    Title = "اعتماد قراءة العداد",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "اعتماد قراءة العداد",
                    CancelText = "إلغاء",
                    Fields = ApproveSwapMeterFields
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "CanApproveRead", Op = "notin", Value = "1", Message = "الإجراء غير متاح حاليا", Priority = 3 }
                    }
                }
            };

            // لا تسجل أزرار القراءات في Toolbar قبل اعتماد SQL واختبارات التكامل.

            // نموذج التنفيذ النهائي: عرض بيانات الطلب فقط حتى اعتماد مصدر
            // تواريخ الاستلام والتسكين ومحاضر العهدة لكل طرف.
            // لا نرسل JSON من حقل قابل للتحرير ولا نفترض أرقام محاضر أو فترات تخصيص.
            // Bind execution identifiers from the scoped party dataset only.
            // Do not accept an arbitrary party or allocation period from a text field.
            if (operationalContract && canExecuteSwap &&
                HasColumns(dt6, "ActionID", "housingSwapDetailsID", "residentInfoID_FK",
                    "housingSwapID", "IsSideWaitingList", "EligiblePeriodCount", "CandidateAssignPeriodID",
                    "PartyFullName", "FromBuildingNo", "ToBuildingNo") &&
                HasColumns(dt4, "ActionID", "housingSwapID"))
            {
                var executionParties = dt6!.AsEnumerable()
                    .GroupBy(r => r["ActionID"].ToString() ?? "")
                    .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.Ordinal);
                foreach (var row in rowsList)
                {
                    foreach (var key in new[] { "p33", "p34", "p46", "p47", "ExecParty1Name", "ExecParty1From", "ExecParty1To", "ExecParty2Name", "ExecParty2From", "ExecParty2To" }) row[key] = null;
                    if (!row.TryGetValue("ActionID", out var id) || id == null ||
                        !row.TryGetValue("housingSwapTypeID_FK", out var type) ||
                        !row.TryGetValue("SwapStatusID", out var status) || status?.ToString() != "2" ||
                        !executionParties.TryGetValue(id.ToString() ?? "", out var parties))
                        continue;
                    int expected = type?.ToString() == "1" ? 1 : type?.ToString() == "2" ? 2 : 0;
                    if (expected == 0 || parties.Count != expected ||
                        parties.Any(x => x.IsNull("housingSwapDetailsID") || x.IsNull("residentInfoID_FK") ||
                            x.IsNull("housingSwapID") || x["IsSideWaitingList"] is not bool ||
                            string.IsNullOrWhiteSpace(x["PartyFullName"].ToString()) ||
                            string.IsNullOrWhiteSpace(x["FromBuildingNo"].ToString()) ||
                            string.IsNullOrWhiteSpace(x["ToBuildingNo"].ToString()) ||
                            (!(bool)x["IsSideWaitingList"] &&
                             (x["EligiblePeriodCount"].ToString() != "1" || x.IsNull("CandidateAssignPeriodID")))))
                        continue;
                    var ordered = parties.OrderBy(x => Convert.ToInt64(x["housingSwapDetailsID"])).ToList();
                    if (ordered.Select(x => x["housingSwapDetailsID"].ToString()).Distinct().Count() != expected ||
                        ordered.Select(x => x["residentInfoID_FK"].ToString()).Distinct().Count() != expected ||
                        ordered.Select(x => x["housingSwapID"].ToString()).Distinct().Count() != 1)
                        continue;
                    var matchingStates = dt4!.AsEnumerable().Where(x => x["ActionID"].ToString() == id.ToString()).ToList();
                    if (matchingStates.Count != 1 || matchingStates[0]["housingSwapID"].ToString() != ordered[0]["housingSwapID"].ToString())
                        continue;
                    row["ExecParty1Name"] = ordered[0]["PartyFullName"].ToString();
                    row["ExecParty1From"] = ordered[0]["FromBuildingNo"].ToString();
                    row["ExecParty1To"] = ordered[0]["ToBuildingNo"].ToString();
                    row["p33"] = ordered[0]["housingSwapDetailsID"].ToString();
                    row["p34"] = (bool)ordered[0]["IsSideWaitingList"] ? null : ordered[0]["CandidateAssignPeriodID"].ToString();
                    if (expected == 2)
                    {
                        row["ExecParty2Name"] = ordered[1]["PartyFullName"].ToString();
                        row["ExecParty2From"] = ordered[1]["FromBuildingNo"].ToString();
                        row["ExecParty2To"] = ordered[1]["ToBuildingNo"].ToString();
                        row["p46"] = ordered[1]["housingSwapDetailsID"].ToString();
                        row["p47"] = (bool)ordered[1]["IsSideWaitingList"] ? null : ordered[1]["CandidateAssignPeriodID"].ToString();
                    }
                    // No readiness flag is enabled by candidate allocation context.
                }
            }

            List<FieldConfig> BuildExecuteSwapFields(bool exchange)
            {
                var fields = new List<FieldConfig>
                {
                    new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                    new FieldConfig { Name = "ActionType", Type = "hidden", Value = "EXECUTEHOUSINGSWAP" },
                    new FieldConfig { Name = "redirectUrl", Type = "hidden", Value = currentUrl },
                    new FieldConfig { Name = "redirectAction", Type = "hidden", Value = PageName },
                    new FieldConfig { Name = "redirectController", Type = "hidden", Value = ControllerName },
                    new FieldConfig { Name = rowIdField, Type = "hidden" },
                    new FieldConfig { Name = "p01", Type = "hidden" },
                    new FieldConfig { Name = "p24", Type = "hidden" },
                    new FieldConfig { Name = "p31", Type = "hidden" },
                    new FieldConfig { Name = "p33", Type = "hidden" },
                    new FieldConfig { Name = "p34", Type = "hidden" },
                    new FieldConfig { Name = "ExecParty1Name", Label = "المستفيد الأول", Type = "text", Readonly = true, ColCss = "12" },
                    new FieldConfig { Name = "ExecParty1From", Label = "من المنزل", Type = "text", Readonly = true, ColCss = "6" },
                    new FieldConfig { Name = "ExecParty1To", Label = "إلى المنزل", Type = "text", Readonly = true, ColCss = "6" },
                    new FieldConfig { Name = "p43", Label = "رقم خطاب الطرف الأول", Type = "text", Required = true, MaxLength = 200, ColCss = "6" },
                    new FieldConfig { Name = "p44", Label = "تاريخ خطاب الطرف الأول", Type = "date", Required = true, Calendar = "gregorian", ColCss = "6" },
                    new FieldConfig { Name = "p45", Label = "جرد عهدة الطرف الأول", Type = "textarea", MaxLength = 4000, ColCss = "12" }
                };
                if (exchange)
                {
                    fields.AddRange(new List<FieldConfig>
                    {
                        new FieldConfig { Name = "p46", Type = "hidden" },
                        new FieldConfig { Name = "p47", Type = "hidden" },
                        new FieldConfig { Name = "ExecParty2Name", Label = "المستفيد الثاني", Type = "text", Readonly = true, ColCss = "12" },
                        new FieldConfig { Name = "ExecParty2From", Label = "من المنزل", Type = "text", Readonly = true, ColCss = "6" },
                        new FieldConfig { Name = "ExecParty2To", Label = "إلى المنزل", Type = "text", Readonly = true, ColCss = "6" },
                        new FieldConfig { Name = "p48", Label = "رقم خطاب الطرف الثاني", Type = "text", Required = true, MaxLength = 200, ColCss = "6" },
                        new FieldConfig { Name = "p49", Label = "تاريخ خطاب الطرف الثاني", Type = "date", Required = true, Calendar = "gregorian", ColCss = "6" },
                        new FieldConfig { Name = "p50", Label = "جرد عهدة الطرف الثاني", Type = "textarea", MaxLength = 4000, ColCss = "12" }
                    });
                }
                return fields;
            }
            TableAction BuildExecuteSwapAction(bool exchange) => new TableAction
            {
                Label = exchange ? "تنفيذ التبادل بين مستفيدين" : "تنفيذ التبديل إلى منزل شاغر",
                Icon = "fa-solid fa-right-left",
                Color = "success",
                IsEdit = true,
                OpenModal = true,
                ModalTitle = "تنفيذ تبديل السكن",
                OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                OpenForm = new FormConfig
                {
                    FormId = exchange ? "HousingSwapExecuteExchangeFields" : "HousingSwapExecuteVacantFields",
                    Title = "تنفيذ تبديل السكن",
                    Method = "post",
                    ActionUrl = "/crud/update",
                    SubmitText = "تنفيذ",
                    CancelText = "رجوع",
                    Fields = BuildExecuteSwapFields(exchange)
                },
                RequireSelection = true,
                MinSelection = 1,
                MaxSelection = 1,
                Guards = new TableActionGuards
                {
                    AppliesTo = "any",
                    DisableWhenAny = new List<TableActionRule>
                    {
                        new TableActionRule { Field = "housingSwapTypeID_FK", Op = "notin", Value = exchange ? "2" : "1", Message = "نوع التبديل غير مطابق", Priority = 3 },
                        new TableActionRule { Field = "housingSwapRequestStatusID_FK", Op = "notin", Value = "5", Message = "الطلب ليس قيد التبديل", Priority = 3 },
                        new TableActionRule { Field = "SwapStatusID", Op = "notin", Value = "2", Message = "لم يكتمل التحضير المالي", Priority = 3 },
                        new TableActionRule { Field = "SwapCanExecute", Op = "notin", Value = "1", Message = "لم تستكمل شروط التنفيذ", Priority = 3 }
                    }
                }
            };
            var ExecuteVacantSwapAction = BuildExecuteSwapAction(false);
            var ExecuteExchangeSwapAction = BuildExecuteSwapAction(true);
            // Both remain detached from toolbar until party display, genuine
            // documents, dates, row hydration and SQL integration are verified.

            var page = new SmartPageViewModel
            {
                PageTitle = dsModel.PageTitle,
                PanelTitle = "طلبات وإجراءات تبديل السكن",
                PanelIcon = "fa-solid fa-right-left",
                TableDS = dsModel,
                TableDS1 = canINSERTHOUSINGSWAPREQUEST ? eligibleDsModel : null,
            };

            if (operationalContract)
            {
                page.TableDS2 = Preview(dt4!, "HousingSwapState", "حالة عمليات التبديل", 3, "housingSwapID",
                    new() { ["ActionID"]="رقم الطلب", ["housingSwapStatusName_A"]="حالة التبديل",
                        ["PartyCount"]="الأطراف", ["PreparedCount"]="الأطراف المحضرة", ["ReservedCount"]="المنازل المحجوزة" });
                if (canReserveSwap)
                    page.TableDS3 = Preview(dt5!, "HousingSwapVacant", "المنازل المؤهلة", 4, "buildingDetailsID",
                        new() { ["buildingDetailsNo"]="رقم المنزل" });
                page.TableDS4 = Preview(dt6!, "HousingSwapParties", "أطراف التبديل", 5, "housingSwapDetailsID",
                    new() { ["ActionID"]="رقم الطلب", ["waitingClassName_A"]="فئة الانتظار",
                        ["PreparationStatus"]="حالة التحضير", ["FinancialCutoffDate"]="تاريخ القطع المالي",
                        ["FromBuildingNo"]="المنزل الحالي", ["ToBuildingNo"]="المنزل المستهدف",
                        ["AllocationContextStatus"]="حالة فترة التخصيص" });
                page.TableDS5 = Preview(dt7!, "HousingSwapMeters", "متابعة العدادات", 6, "housingSwapBuildingReservationID",
                    new() { ["ActionID"]="رقم الطلب", ["buildingDetailsID_FK"]="معرف المنزل",
                        ["RequiredMeterCount"]="عدادات الاستهلاك المؤهلة (أولي)", ["ApprovedMeterCount"]="القراءات المعتمدة" });
                if (canPrepareSwap || canExecuteSwap || canCancelSwap)
                    page.TableDS6 = Preview(dt8!, "HousingSwapBalances", "مؤشرات الرصيد الأولية", 7, "housingSwapDetailsID",
                        new() { ["ActionID"]="رقم الطلب", ["DebtGroups"]="مجموعات المديونية",
                            ["SurplusGroups"]="مجموعات الفوائض", ["InvalidGroups"]="مجموعات تحتاج تحقق" });
            }
            if (meterDsModel != null)
                page.TableDS7 = meterDsModel;
            if (operationalAccess)
                page.Alerts.Add(new SmartPageAlert { Tone = "warning",
                    Message = operationalContract
                        ? "البيانات التشغيلية للمتابعة فقط؛ إجراءات الحجز والتحضير والتنفيذ والإلغاء غير متاحة حتى اكتمال الاختبارات."
                        : "مصدر البيانات التشغيلي غير مكتمل؛ لم يتم تفعيل إجراءات التبديل الجديدة." });

            return View("HousingSwapManagement/HousingSwapRequest", page);
        }
    }
}
