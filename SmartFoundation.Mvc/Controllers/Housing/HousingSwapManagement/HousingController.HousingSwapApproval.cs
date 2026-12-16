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
        public async Task<IActionResult> HousingSwapApproval([FromServices] RequestScopedDataLoadService requestDataLoad)
        {
            // قراءة السيشن والكونتكست
            if (!InitPageContext(out var redirect))
                return redirect!;

            ControllerName = nameof(Housing);
            PageName = string.IsNullOrWhiteSpace(PageName) ? "HousingSwapApproval" : PageName;

            var ddlParameters = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase)
            {
                ["pageName_"] = PageName ?? "HousingSwapApproval"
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
            bool canAPPROVEHOUSINGSWAPREQUEST = false;
            bool canREJECTHOUSINGSWAPREQUEST = false;

            // صلاحيات
            foreach (DataRow row in permissionTable.Rows)
            {
                var permissionName = row["permissionTypeName_E"]?.ToString()?.Trim().ToUpper();
                if (permissionName == "APPROVEHOUSINGSWAPREQUEST") canAPPROVEHOUSINGSWAPREQUEST = true;
                if (permissionName == "REJECTHOUSINGSWAPREQUEST") canREJECTHOUSINGSWAPREQUEST = true;
            }

            if (!canAPPROVEHOUSINGSWAPREQUEST && !canREJECTHOUSINGSWAPREQUEST)
            {
                TempData["Error"] = "تم رصد دخول غير مصرح به انت لاتملك صلاحية للوصول الى هذه الصفحة";
                return RedirectToAction("Index", "Home");
            }

            if (dt1 == null)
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
                dict["p24"] = Get("RowVersionToken");
                dict["p25"] = Get("secondRootActionID_FK");
                dict["p26"] = Get("consentReference");
                dict["p27"] = Get("consentDate");
                dict["p28"] = Get("secondFullname");
                dict["p29"] = Get("secondBuildingDetailsNo");
                rowsList.Add(dict);
            }

            var currentUrl = Request.Path + Request.QueryString;

            var ApproveFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "APPROVEHOUSINGSWAPREQUEST" },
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
                    ColCss = "12",
                    Disabled = true,
                    Options = new List<OptionItem>
                    {
                        new OptionItem { Value = "1", Text = "تبديل إلى منزل شاغر" },
                        new OptionItem { Value = "2", Text = "تبديل بين ساكنين" }
                    },
                    ShowFieldsWhen = new Dictionary<string, List<string>>
                    {
                        ["1"] = new(),
                        ["2"] = new() { "p28", "p29", "p26", "p27" }
                    }
                },
                new FieldConfig { Name = "p28", Label = "اسم الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p29", Label = "منزل الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p26", Label = "مرجع الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p27", Label = "تاريخ الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },


                new FieldConfig { Name = "p23", Label = "ملاحظات الاعتماد", Type = "textarea", ColCss = "12", Required = false, MaxLength = 1000 },
            };

            var RejectFields = new List<FieldConfig>
            {
                new FieldConfig { Name = "pageName_", Type = "hidden", Value = PageName },
                new FieldConfig { Name = "ActionType", Type = "hidden", Value = "REJECTHOUSINGSWAPREQUEST" },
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
                    ColCss = "12",
                    Disabled = true,
                    Options = new List<OptionItem>
                    {
                        new OptionItem { Value = "1", Text = "تبديل إلى منزل شاغر" },
                        new OptionItem { Value = "2", Text = "تبديل بين ساكنين" }
                    },
                    ShowFieldsWhen = new Dictionary<string, List<string>>
                    {
                        ["1"] = new(),
                        ["2"] = new() { "p28", "p29", "p26", "p27" }
                    }
                },
                new FieldConfig { Name = "p28", Label = "اسم الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p29", Label = "منزل الساكن الثاني", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p26", Label = "مرجع الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p27", Label = "تاريخ الموافقة المشتركة", Type = "text", ColCss = "6", Readonly = true },
                new FieldConfig { Name = "p23", Label = "سبب الرفض", Type = "textarea", ColCss = "12", Required = true, MaxLength = 1000 },
            };

            var dsModel = new SmartTableDsModel
            {
                PageTitle = "اعتماد طلبات تبديل السكن",
                PanelTitle = "طلبات بانتظار الاعتماد",
                TabelLabel = "طلبات بانتظار الاعتماد",
                Columns = dynamicColumns,
                Rows = rowsList,
                RowIdField = rowIdField,
                StorageKey = "HousingSwapApprovals",
                PageSize = 10,
                PageSizes = new List<int> { 10, 25, 50, 200 },
                QuickSearchFields = dynamicColumns.Where(c => c.Visible).Select(c => c.Field).ToList(),
                Searchable = true,
                AllowExport = false,
                ShowPageSizeSelector = true,
                EnableCellCopy = true,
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
                    ShowEdit = canAPPROVEHOUSINGSWAPREQUEST,
                    ShowDelete = canREJECTHOUSINGSWAPREQUEST,
                    Edit = new TableAction
                    {
                        Label = "اعتماد الطلب",
                        Icon = "fa-solid fa-check",
                        Color = "success",
                        IsEdit = true,
                        OpenModal = true,
                        ModalTitle = "اعتماد الطلب",
                        OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                        OpenForm = new FormConfig
                        {
                            FormId = "HousingSwapApproveFields",
                            Title = "اعتماد الطلب",
                            Method = "post",
                            ActionUrl = "/crud/update",
                            SubmitText = "اعتماد الطلب",
                            CancelText = "إلغاء",
                            Fields = ApproveFields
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
                                    Value = "2",
                                    Message = "لا يمكن تنفيذ العملية في الحالة الحالية",
                                    Priority = 3
                                }
                            }
                        }
                    },
                    Delete = new TableAction
                    {
                        Label = "رفض الطلب",
                        Icon = "fa-solid fa-xmark",
                        Color = "danger",
                        IsEdit = true,
                        OpenModal = true,
                        ModalTitle = "رفض الطلب",
                        OnBeforeOpenJs = "sfRouteEditForm(table, act);",
                        OpenForm = new FormConfig
                        {
                            FormId = "HousingSwapRejectFields",
                            Title = "رفض الطلب",
                            Method = "post",
                            ActionUrl = "/crud/update",
                            SubmitText = "رفض الطلب",
                            CancelText = "إلغاء",
                            Fields = RejectFields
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
                PanelTitle = "اعتماد طلبات تبديل السكن",
                PanelIcon = "fa-solid fa-clipboard-check",
                TableDS = dsModel,
            };

            return View("HousingSwapManagement/HousingSwapApproval", page);
        }
    }
}
