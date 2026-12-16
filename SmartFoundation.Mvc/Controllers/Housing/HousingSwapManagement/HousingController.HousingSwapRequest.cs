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
            PageName = string.IsNullOrWhiteSpace(PageName) ? "HousingSwapRequest" : PageName;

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

            // صلاحيات
            foreach (DataRow row in permissionTable.Rows)
            {
                var permissionName = row["permissionTypeName_E"]?.ToString()?.Trim().ToUpper();
                if (permissionName == "INSERTHOUSINGSWAPREQUEST") canINSERTHOUSINGSWAPREQUEST = true;
                if (permissionName == "UPDATEHOUSINGSWAPREQUEST") canUPDATEHOUSINGSWAPREQUEST = true;
                if (permissionName == "CANCELHOUSINGSWAPREQUEST") canCANCELHOUSINGSWAPREQUEST = true;
                if (permissionName == "SUBMITHOUSINGSWAPREQUEST") canSUBMITHOUSINGSWAPREQUEST = true;
            }

            if (!canINSERTHOUSINGSWAPREQUEST && !canUPDATEHOUSINGSWAPREQUEST && !canCANCELHOUSINGSWAPREQUEST && !canSUBMITHOUSINGSWAPREQUEST)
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

            var page = new SmartPageViewModel
            {
                PageTitle = dsModel.PageTitle,
                PanelTitle = "طلبات وإجراءات تبديل السكن",
                PanelIcon = "fa-solid fa-right-left",
                TableDS = dsModel,
                TableDS1 = canINSERTHOUSINGSWAPREQUEST ? eligibleDsModel : null,
            };

            return View("HousingSwapManagement/HousingSwapRequest", page);
        }
    }
}
