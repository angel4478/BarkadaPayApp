classdef BarkadaPayApp < matlab.apps.AppBase
properties (Access = public)
UIFigure matlab.ui.Figure
MemberNameField matlab.ui.control.EditField
AddMemberButton matlab.ui.control.Button
MemberTable matlab.ui.control.Table
MemberSectionLabel matlab.ui.control.Label
TargetGoalField matlab.ui.control.NumericEditField
SetGoalButton matlab.ui.control.Button
GoalLabel matlab.ui.control.Label
DepositAmountField matlab.ui.control.NumericEditField
DepositMemberDropdown matlab.ui.control.DropDown
DepositButton matlab.ui.control.Button
WalletBalanceLabel matlab.ui.control.Label
DepositSectionLabel matlab.ui.control.Label
PayerDropdown matlab.ui.control.DropDown
ExpenseAmountField matlab.ui.control.NumericEditField
ExpenseDescriptionField matlab.ui.control.EditField
AddExpenseButton matlab.ui.control.Button
ExpenseSectionLabel matlab.ui.control.Label
ExpenseLogTable matlab.ui.control.Table
DepositStatusTable matlab.ui.control.Table
ComputeButton matlab.ui.control.Button
ResultsTable matlab.ui.control.Table
ResultsSectionLabel matlab.ui.control.Label
ResetButton matlab.ui.control.Button
ContributionChart matlab.ui.control.UIAxes
ShareChart matlab.ui.control.UIAxes
SharedWalletTable matlab.ui.control.Table
SyncIconLabel matlab.ui.control.Label
end
properties (Access = private)
Members = {}
Balances = []
WalletBalance = 0
GoalAmount = 0
ExpenseLog = table(strings(0,1), zeros(0,1), strings(0,1),NaT(0,1),'VariableNames', {'Member', 'Amount', 'Description', 'Timestamp'});
Deposits = []
MemberColors = containers.Map
ThingSpeakChannelID = 3027181;
ThingSpeakWriteKey = 'X4RFJH35JOC2BSGK';
ThingSpeakReadKey = 'TUMXXXBQDD16OHTJ';
SyncTimer
end
methods (Access = private)
function startupFcn(app)
app.SyncTimer = timer( 'ExecutionMode', 'fixedRate', 'Period', 30, 'TimerFcn', @(~,~) app.autoSyncThingSpeak(), 'StartDelay', 2);
start(app.SyncTimer);
iconWidth = 30;
iconHeight = 30;
margin = 10;
figWidth = app.UIFigure.Position(3);
figHeight = app.UIFigure.Position(4);
app.SyncIconLabel.Position = [figWidth - iconWidth - margin, figHeight - iconHeight - margin, iconWidth, iconHeight];
app.SyncIconLabel.Text = '✅';
app.SyncIconLabel.FontSize = 20;
app.SyncIconLabel.Tooltip = 'Synced';
end
function AddMemberButtonPushed(app, ~)
name = strtrim(app.MemberNameField.Value);
if isempty(name)
uialert(app.UIFigure, 'Member name cannot be empty.', 'Input Error');
return;
elseif ismember(name, app.Members)
uialert(app.UIFigure, 'Member already exists.', 'Input Error');
return;
end
app.Members{end+1} = name;
app.Balances(end+1) = 0;
app.Deposits(end+1) = 0;
app.MemberTable.Data = table(app.Members', app.Balances', 'VariableNames', {'Name','Balance'});
app.PayerDropdown.Items = app.Members;
app.DepositMemberDropdown.Items = app.Members;
app.MemberNameField.Value = '';
updateDepositStatus(app);
updateSharedWalletTable(app);
end
function SetGoalButtonPushed(app, ~)
goal = app.TargetGoalField.Value;
if goal <= 0
uialert(app.UIFigure, 'Target goal must be greater than 0.', 'Input Error');
return;
end
app.GoalAmount = goal;
app.GoalLabel.Text = sprintf('Target Goal: PHP %.2f', goal);
updateDepositStatus(app);
end
function DepositButtonPushed(app, ~)
amount = app.DepositAmountField.Value;
member = app.DepositMemberDropdown.Value;
if isempty(member)
uialert(app.UIFigure, 'Select a member to deposit.', 'Input Error');
return;
end
if amount <= 0
uialert(app.UIFigure, 'Deposit must be greater than 0.', 'Input Error');
return;
end
idx = find(strcmp(app.Members, member));
app.Deposits(idx) = app.Deposits(idx) + amount;
app.Balances(idx) = app.Balances(idx) + amount;
app.MemberTable.Data = table(app.Members', app.Balances', 'VariableNames', {'Name', 'Balance'});
app.WalletBalance = app.WalletBalance + amount;
app.WalletBalanceLabel.Text = sprintf('Wallet: PHP %.2f', app.WalletBalance);
app.DepositAmountField.Value = 0;
updateDepositStatus(app);
updateSharedWalletTable(app);
end
function AddExpenseButtonPushed(app, ~)
payer = app.PayerDropdown.Value;
amount = app.ExpenseAmountField.Value;
desc = strtrim(app.ExpenseDescriptionField.Value);
if amount <= 0 || isempty(payer)
uialert(app.UIFigure, 'Enter a valid expense and select a member.', 'Input Error');
return;
end
if app.WalletBalance < amount
uialert(app.UIFigure, 'Not enough funds in wallet.', 'Insufficient Balance');
return;
end
idx = find(strcmp(app.Members, payer));
app.Balances(idx) = app.Balances(idx) - amount;
app.WalletBalance = app.WalletBalance - amount;
app.WalletBalanceLabel.Text = sprintf('Wallet: PHP %.2f', app.WalletBalance);
newEntry = {payer, amount, desc, datetime('now')};
app.ExpenseLog = [app.ExpenseLog; newEntry];
app.ExpenseLogTable.Data = app.ExpenseLog;
app.MemberTable.Data = table(app.Members', app.Balances', 'VariableNames',{'Name','Balance'});
app.ExpenseAmountField.Value = 0;
app.ExpenseDescriptionField.Value = '';
updateSharedWalletTable(app);
end
function ComputeButtonPushed(app, ~)
if isempty(app.Members)
uialert(app.UIFigure, 'No members to compute settlement.', 'Error');
return;
end
n = numel(app.Members);
totalExpenses = sum(app.ExpenseLog.Amount);
fairShare = totalExpenses / n;
names = app.Members(:);
deposits = app.Deposits(:);
spent = zeros(n,1);
for i = 1:n
spent(i) = sum(app.ExpenseLog.Amount(strcmp(app.ExpenseLog.Member, app.Members{i})));
end
netBalance = deposits - fairShare;
status = strings(n,1);
for i = 1:n
if netBalance(i) > 0
status(i) = sprintf('Can still spend PHP %.2f', netBalance(i));
elseif netBalance(i) < 0
status(i) = sprintf('Owes PHP %.2f', abs(netBalance(i)));
else
status(i) = 'Settled';
end
end
resultTable = table(names, deposits, spent, repmat(fairShare, n, 1), netBalance, status, 'VariableNames', {'Name', 'Deposited', 'Spent', 'FairShare', 'Balance', 'Status'});
app.ResultsTable.Data = resultTable;
endupdateCharts(app);
end
function ResetButtonPushed(app, ~)
app.Members = {};
app.Balances = [];
app.Deposits = [];
app.WalletBalance = 0;
app.GoalAmount = 0;
app.ExpenseLog = table([], [], [], [], 'VariableNames', {'Member', 'Amount', 'Description','Timestamp'});
app.MemberColors = containers.Map;
app.MemberNameField.Value = '';
app.TargetGoalField.Value = 0;
app.DepositAmountField.Value = 0;
app.ExpenseAmountField.Value = 0;
app.ExpenseDescriptionField.Value = '';
app.WalletBalanceLabel.Text = 'Wallet: PHP 0.00';
app.GoalLabel.Text = 'Target Goal: PHP 0.00';
app.MemberTable.Data = {};
app.ExpenseLogTable.Data = {};
app.DepositStatusTable.Data = {};
app.SharedWalletTable.Data = {};
app.ResultsTable.Data = {};
cla(app.ContributionChart);
cla(app.ShareChart);
app.PayerDropdown.Items = {};
app.DepositMemberDropdown.Items = {};
end
function updateSharedWalletTable(app)
T = table(app.Members', app.Deposits', 'VariableNames', {'Name','Deposited'});
app.SharedWalletTable.Data = T;
end
function updateCharts(app)
if isempty(app.Members)
return;
end
n = numel(app.Members);
paid = zeros(1, n);
for i = 1:n
paid(i) = sum(app.ExpenseLog.Amount(strcmp(app.ExpenseLog.Member,app.Members{i})));
end
for i = 1:n
if ~isKey(app.MemberColors, app.Members{i})
app.MemberColors(app.Members{i}) = rand(1, 3);
end
end
cla(app.ContributionChart);
bar(app.ContributionChart, paid, 'FaceColor', 'flat');
for i = 1:n
app.ContributionChart.Children.CData(i,:) = app.MemberColors(app.Members{i});
end
app.ContributionChart.XTick = 1:n;
app.ContributionChart.XTickLabel = app.Members;
app.ContributionChart.Title.String = 'Expense Contributions';
app.ContributionChart.XLabel.String = 'Members';
app.ContributionChart.YLabel.String = 'PHP';
cla(app.ShareChart);
pie(app.ShareChart, paid, app.Members);
app.ShareChart.Title.String = 'Expense Share';
end
function updateDepositStatus(app)
if isempty(app.Members) || app.GoalAmount == 0
app.DepositStatusTable.Data = {};
return;
end
n = numel(app.Members);
fair = app.GoalAmount / n;
remaining = fair - app.Deposits(:);
progress = app.Deposits(:) / fair;
status = table(app.Members', app.Deposits', remaining, round(progress * 100),'VariableNames', {'Name','Deposited','Remaining','Progress'});
app.DepositStatusTable.Data = status;
cla(app.ContributionChart);
for i = 1:n
if ~isKey(app.MemberColors, app.Members{i})
app.MemberColors(app.Members{i}) = rand(1, 3);
end
end
bar(app.ContributionChart, app.Deposits, 'FaceColor', 'flat');
for i = 1:n
app.ContributionChart.Children.CData(i,:) = app.MemberColors(app.Members{i});
end
app.ContributionChart.XTick = 1:n;
app.ContributionChart.XTickLabel = a.Members;
app.ContributionChart.Title.String = 'Deposit Progress Toward Goal';
app.ContributionChart.XLabel.String = 'Members';
app.ContributionChart.YLabel.String = 'PHP Deposited';
end
end
methods (Access = public)
function app = BarkadaPayApp
createComponents(app);
app.ResetButton.ButtonPushedFcn = @(btn,event) ResetButtonPushed(app);
end
end
methods (Access = private)
end
end
function createComponents(app)
% Create UIFigure and hide until all components are created
app.UIFigure = uifigure('Visible', 'off');
app.UIFigure.Position = [100 100 1000 600];
app.UIFigure.Name = 'BarkadaPay';
% Add Member Section
app.MemberSectionLabel = uilabel(app.UIFigure);
app.MemberSectionLabel.Text = 'Add Member';
app.MemberSectionLabel.Position = [20 560 150 22];
app.MemberNameField = uieditfield(app.UIFigure, 'text');
app.MemberNameField.Position = [20 530 150 22];
app.AddMemberButton = uibutton(app.UIFigure, 'push');
app.AddMemberButton.Text = 'Add';
app.AddMemberButton.Position = [180 530 50 22];
app.AddMemberButton.ButtonPushedFcn = @(btn,event) AddMemberButtonPushed(app);
app.MemberTable = uitable(app.UIFigure);
app.MemberTable.Position = [20 400 300 120];
% Goal Setting Section
app.TargetGoalField = uieditfield(app.UIFigure, 'numeric');
app.TargetGoalField.Position = [350 530 100 22];
app.SetGoalButton = uibutton(app.UIFigure, 'push');
app.SetGoalButton.Text = 'Set Goal';
app.SetGoalButton.Position = [460 530 100 22];
app.SetGoalButton.ButtonPushedFcn = @(btn,event) SetGoalButtonPushed(app);
app.GoalLabel = uilabel(app.UIFigure);
app.GoalLabel.Position = [350 560 250 22];
app.GoalLabel.Text = 'Target Goal: Not Set';
% Deposit Section
app.DepositSectionLabel = uilabel(app.UIFigure);
app.DepositSectionLabel.Text = 'Deposit';
app.DepositSectionLabel.Position = [20 360 100 22];
app.DepositMemberDropdown = uidropdown(app.UIFigure);
app.DepositMemberDropdown.Position = [20 330 150 22];
app.DepositAmountField = uieditfield(app.UIFigure, 'numeric');
app.DepositAmountField.Position = [180 330 100 22];
app.DepositButton = uibutton(app.UIFigure, 'push');
app.DepositButton.Text = 'Deposit';
app.DepositButton.Position = [290 330 70 22];
app.DepositButton.ButtonPushedFcn = @(btn,event) DepositButtonPushed(app);
app.WalletBalanceLabel = uilabel(app.UIFigure);
app.WalletBalanceLabel.Text = '💰 Shared Wallet Balance: PHP 0.00';
app.WalletBalanceLabel.FontWeight = 'bold';
app.WalletBalanceLabel.Position = [350 500 300 22];
% Deposit Status Table
app.DepositStatusTable = uitable(app.UIFigure);
app.DepositStatusTable.Position = [20 150 340 140];
% Expense Section
app.ExpenseSectionLabel = uilabel(app.UIFigure);
app.ExpenseSectionLabel.Text = 'Add Expense';
app.ExpenseSectionLabel.Position = [400 360 150 22];
app.PayerDropdown = uidropdown(app.UIFigure);
app.PayerDropdown.Position = [400 330 150 22];
app.ExpenseAmountField = uieditfield(app.UIFigure, 'numeric');
app.ExpenseAmountField.Position = [560 330 100 22];
app.ExpenseDescriptionField = uieditfield(app.UIFigure, 'text');
app.ExpenseDescriptionField.Position = [670 330 150 22];
app.AddExpenseButton = uibutton(app.UIFigure, 'push');
app.AddExpenseButton.Text = 'Add Expense';
app.AddExpenseButton.Position = [830 330 100 22];
app.AddExpenseButton.ButtonPushedFcn = @(btn,event) AddExpenseButtonPushed(app);
app.ExpenseLogTable = uitable(app.UIFigure);
app.ExpenseLogTable.Position = [400 150 530 140];
% Results Section
app.ResultsSectionLabel = uilabel(app.UIFigure);
app.ResultsSectionLabel.Text = 'Settlement Results';
app.ResultsSectionLabel.Position = [20 120 200 22];
app.ComputeButton = uibutton(app.UIFigure, 'push');
app.ComputeButton.Text = 'Compute';
app.ComputeButton.Position = [20 90 100 22];
app.ComputeButton.ButtonPushedFcn = @(btn,event) ComputeButtonPushed(app);
app.ResultsTable = uitable(app.UIFigure);
app.ResultsTable.Position = [20 20 340 60];
% Reset Button
app.ResetButton = uibutton(app.UIFigure, 'push');
app.ResetButton.Position = [150 90 100 22];
app.ResetButton.Text = 'Reset';
app.ResetButton.ButtonPushedFcn = @(btn, event) ResetButtonPushed(app);
% Charts
app.ContributionChart = uiaxes(app.UIFigure);
app.ContributionChart.Position = [400 20 250 120];
app.ShareChart = uiaxes(app.UIFigure);
app.ShareChart.Position = [680 20 250 120];
% Show the figure
app.UIFigure.Visible = 'on';
end
function jsonStr = encodeAppData(app)
dataStruct.Members = app.Members;
dataStruct.Balances = app.Balances;
dataStruct.Deposits = app.Deposits;
dataStruct.WalletBalance = app.WalletBalance;
dataStruct.GoalAmount = app.GoalAmount;
if istable(app.ExpenseLog)
dataStruct.ExpenseLog = table2struct(app.ExpenseLog);
else
dataStruct.ExpenseLog = app.ExpenseLog;
end
jsonStr = jsonencode(dataStruct);
end
function decodeAppData(app, jsonStr)
try
dataStruct = jsondecode(jsonStr);
app.Members = dataStruct.Members;
app.Balances = dataStruct.Balances;
app.Deposits = dataStruct.Deposits;
app.WalletBalance = dataStruct.WalletBalance;
app.GoalAmount = dataStruct.GoalAmount;
if isstruct(dataStruct.ExpenseLog)
app.ExpenseLog = struct2table(dataStruct.ExpenseLog);
else
app.ExpenseLog = dataStruct.ExpenseLog;
end
app.MemberTable.Data = table(app.Members', app.Balances', 'VariableNames', {'Name', 'Balance'});
app.ExpenseLogTable.Data = app.ExpenseLog;
app.PayerDropdown.Items = app.Members;
app.DepositMemberDropdown.Items = app.Members;
app.GoalLabel.Text = sprintf('Target Goal: PHP %.2f', app.GoalAmount);
app.WalletBalanceLabel.Text = sprintf('Wallet: PHP %.2f', app.WalletBalance);
updateDepositStatus(app);
updateSharedWalletTable(app);
updateCharts(app);
catch ME
uialert(app.UIFigure, 'Failed to decode shared data from ThingSpeak.', 'Decode Error');
disp(ME.message);
end
end
function updateSummaryTable(app)
[uniqueNames, ~, nameIdx] = unique(app.Expenses(:, 3));
numPeople = numel(uniqueNames);
summary = cell(numPeople, 2);
for i = 1:numPeople
personExpenses = app.Expenses(nameIdx == i, 2);
summary{i, 1} = uniqueNames{i};
summary{i, 2} = sum([personExpenses{:}]);
end
app.SummaryTable.Data = cell2table(summary, 'VariableNames', {'Person', 'TotalExpense'});
dataToSend = struct();
dataToSend.field1 = strjoin(app.Members, ', ');
dataToSend.field2 = strjoin(string(app.Balances), ', ');
dataToSend.field3 = num2str(app.WalletBalance);
dataToSend.field4 = num2str(app.GoalAmount);
if istable(app.ExpenseLog)
expenseSummary = sprintf('%d expenses', height(app.ExpenseLog));
elseif iscell(app.ExpenseLog)
expenseSummary = sprintf('%d expenses', numel(app.ExpenseLog));
else
expenseSummary = 'No expenses';
end
dataToSend.field5 = expenseSummary;
dataToSend.field6 = strjoin(string(app.Deposits), ', ');
app.DataToSend = dataToSend;
end
function syncFunction(app, channelID, writeAPIKey, readAPIKey)
try
app.SyncIconLabel.Text = "🔄";
writeURL = sprintf("https://api.thingspeak.com/update?api_key=%s", writeAPIKey);
data = app.DataToSend;
fields = fieldnames(data);
for i = 1:numel(fields)
field = fields{i};
value = data.(field);
if ~isempty(value)
writeURL = writeURL + "&" + field + "=" + urlencode(value);
end
end
webwrite(writeURL, struct());
readURL = sprintf("https://api.thingspeak.com/channels/%s/feeds.json?results=1&api_key=%s", ...
channelID, readAPIKey);
response = webread(readURL);
if ~isempty(response.feeds)
feed = response.feeds(1);
app.Members = strsplit(feed.field1, ', ');
app.Balances = str2double(strsplit(feed.field2, ', '));
app.WalletBalance = str2double(feed.field3);
app.GoalAmount = str2double(feed.field4);
app.Deposits = str2double(strsplit(feed.field6, ', '));
updateSummaryTable(app);
end
app.SyncIconLabel.Text = "✅";
catch
app.SyncIconLabel.Text = "⚠️";
end
end
function autoSyncer(app)
channelID = '3027181';
writeAPIKey = 'X4RFJH35JOC2BSGK';
readAPIKey = 'TUMXXXBQDD16OHTJ';
if isfield(app, 'AutoSyncTimer') && isvalid(app.AutoSyncTimer)
stop(app.AutoSyncTimer);
delete(app.AutoSyncTimer);
end
app.AutoSyncTimer = timer('ExecutionMode', 'fixedSpacing', 'Period', 10, 'TimerFcn', @(~,~) syncFunction(app, channelID, writeAPIKey, readAPIKey));
start(app.AutoSyncTimer);
end
