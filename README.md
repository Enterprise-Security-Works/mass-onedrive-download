# Sentinel KQL query to detect mass downloads and syncs in OneDrive and SharePoint
Accessing files on SharePoint generates events in Sentinel:

| Test Case | Operation type in the OfficeActivity table|
|----|----|
|OneDrive sync|FileSyncDownloadedFull|
|Browser download off SharePoint Online|FileDownloaded|
|Graph API|FileDownloaded|
|ChatGPT SharePoint plugin|FileDownloaded|

You will get one event per file. [Ingesting the OfficeActivity table into Sentinel is free](https://learn.microsoft.com/en-us/azure/sentinel/billing).

## Sentinel KQL query

The [mass-onedrive-download.kql](mass-onedrive-download.kql) Sentinel KQL query lets you detect spikes in `FileSyncDownloadedFull` and `FileDownloaded` activity i.e. too many files in a short amount of time.

Run it manually in Sentinel or schedule it as a Sentinel Analytics Rule (for free) every 5 minutes or as an Azure Monitor Alert rule (at a cost) every 1 minute. Once triggered, this query will generate duplicates, because of the sliding window technique. You may want to suppress duplicates in both the KQL query and the rule configuration.

To make OneDrive Sync activity spikes even more pronounced, you can follow a [Dehydrate to Detect strategy](https://www.linkedin.com/pulse/use-lose-dehydrate-detect-onedrive-exfiltration-dimitris-tsapakidis-qtj4f/) to ensure only actively used files stay cached (hydrated).

## Test Cases

You can view the raw activity events with `OfficeActivity | where Operation in ("FileSyncDownloadedFull", "FileDownloaded")| where UserId == @"testuser@your-tenant.com"`

To get different triggers by this KQL script you should either run the following tests using a different account per test or wait for six hours after the previous test has run.

### Sync files in OneDrive

Syncing (hydrating) files in OneDrive will generate events with `Operation = FileSyncDownloadedFull` in the `OfficeActivity` table.

In OneDrive, find a folder that contains at least 300 files, including in subfolders. Initialize the test by right-clicking on the folder and selecting `Free up space`. OneDrive will dehydrate any cached files. Then right-click on it again and select `Always keep on this device`. This will generate at least 300 `FileSyncDownloadedFull` events that the KQL query should detect.

### Download files off SharePoint Online using a browser

Downloading files off SharePoint Online with a browser will generate events with `Operation = FileDownloaded` in the `OfficeActivity` table.

Find the same folder on SharePoint Online using a browser. Select the folder name and click on Download. This will download all the files in a ZIP file. This will generate at least 300 `FileDownloaded` events that the KQL query should detect.

### Download files off SharePoint using Graph API via PowerShell

Downloading files using Graph API will generate events with `Operation = FileDownloaded` in the `OfficeActivity` table.

Here is a sample PowerShell script that will require authentication and consent to use Graph API: [download-sharepoint-files-using-GraphAPI.ps1](download-sharepoint-files-using-GraphAPI.ps1). Run it as `.\download-sharepoint-files-using-GraphAPI.ps1 -FolderUrl "https://your-tenant.sharepoint.com/sites/your-site/Shared%20Documents/your-folder"`

Run the script from an empty test directory. It saves files there and overwrites files with matching paths on reruns.

### Download files off SharePoint from ChatGPT

Getting ChatGPT to access your files using the SharePoint plugin will generate events with `Operation = FileDownloaded` in the `OfficeActivity` table.

Here is a sample ChatGPT prompt:

`Can you open all the files you find in https://your-tenant.sharepoint.com/sites/your-site/Shared%20Documents/your-folder. Recurse into subfolders. Open the files but do not show me the contents. Enumerate the files you opened here.`

It is likely though to be throttled by SharePoint with `HTTP 429 (“Too many requests”)` and `wait at least XX seconds`.

