codeunit 50209 "Feature Upgrade"
{
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    begin
        UpgradeFeatureA();
        UpgradeFeatureB();
    end;

    local procedure UpgradeFeatureA()
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppInfo.DataVersion().Major < 14 then
            InitializeFeatureA();
    end;

    local procedure UpgradeFeatureB()
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppInfo.DataVersion().Major = 14 then
            InitializeFeatureB();
    end;

    local procedure InitializeFeatureA() begin end;
    local procedure InitializeFeatureB() begin end;
}
