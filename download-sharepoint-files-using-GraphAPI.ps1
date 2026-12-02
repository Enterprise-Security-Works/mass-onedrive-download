# This demo downloads a SharePoint folder recursively to generate download audit events.
# Run it from an empty test directory. Downloads go into the current directory,
# and reruns overwrite files with matching paths.

# Pass a quoted, direct SharePoint folder URL to -FolderUrl:
#   https://<tenant>.sharepoint.com/sites/<site>/<library>/<folder>
#   https://<tenant>.sharepoint.com/teams/<site>/<library>/<folder>
# Use %20 for spaces. Nested folders are supported. Omit the folder path
# to download the library root. Use the direct path instead of a sharing link
# or a library view URL that stores the folder in a query parameter.
#
# Example:
# .\download-sharepoint-files-using-GraphAPI.ps1 -FolderUrl "https://your-tenant.sharepoint.com/sites/your-site/Shared%20Documents/your-folder"

param(
    [Parameter(Mandatory = $true)]
    [string]$FolderUrl
)

$ErrorActionPreference = "Stop"

# Check for Microsoft Graph PowerShell
if (-not (Get-Module -ListAvailable Microsoft.Graph.Authentication)) {
    Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
}

# Authenticate as the current user
Connect-MgGraph -Scopes "Sites.Read.All", "Files.Read.All" `
    -ContextScope Process

# Parse the SharePoint URL
$Uri = [System.Uri]$FolderUrl
$SiteHost = $Uri.Host
$Path = [System.Uri]::UnescapeDataString($Uri.AbsolutePath)

$Parts = $Path.Trim("/") -split "/"

if ($Parts.Count -lt 3 -or $Parts[0] -notin @("sites", "teams")) {
    throw "Expected a standard SharePoint site and library URL."
}

$SitePath = "/" + ($Parts[0..1] -join "/")
$LibraryPath = "$SitePath/$($Parts[2])"

# Resolve the SharePoint site
$Graph = "https://graph.microsoft.com/v1.0"

$Site = Invoke-MgGraphRequest -Method GET `
    -Uri "$Graph/sites/${SiteHost}:${SitePath}"

# Identify the document library
$Drives = Invoke-MgGraphRequest -Method GET `
    -Uri "$Graph/sites/$($Site.id)/drives"

$Drive = $Drives.value | Where-Object {
    [System.Uri]::UnescapeDataString(
        ([System.Uri]$_.webUrl).AbsolutePath
    ).TrimEnd("/") -eq $LibraryPath
} | Select-Object -First 1

if (-not $Drive) {
    throw "Document library not found."
}

$FolderPath = $Path.Substring($LibraryPath.Length).Trim("/")

Write-Host "Site: $SitePath"
Write-Host "Library: $($Drive.name)"
Write-Host "Folder: $FolderPath"
Write-Host "Destination: $($PWD.Path)"

function Save-DriveFolder {
    param([string]$ChildrenUrl, [string]$Destination)

    [void][System.IO.Directory]::CreateDirectory($Destination)

    while ($ChildrenUrl) {
        $Page = Invoke-MgGraphRequest -Method GET -Uri $ChildrenUrl

        foreach ($Item in $Page.value) {
            $LocalPath = Join-Path $Destination $Item.name
            $ItemUrl = "$Graph/drives/$($Drive.id)/items/$($Item.id)"

            if ($null -ne $Item.folder) {
                Save-DriveFolder -ChildrenUrl "$ItemUrl/children" -Destination $LocalPath
            }
            elseif ($null -ne $Item.file) {
                Write-Host "Downloading $LocalPath"
                $File = Invoke-MgGraphRequest -Method GET -Uri $ItemUrl
                Invoke-WebRequest -UseBasicParsing -Uri $File['@microsoft.graph.downloadUrl'] -OutFile $LocalPath
            }
        }

        $ChildrenUrl = $Page['@odata.nextLink']
    }
}

$RootUrl = "$Graph/drives/$($Drive.id)/root"
$ChildrenUrl = "$RootUrl/children"
if ($FolderPath) {
    $EncodedPath = ($FolderPath -split "/" | ForEach-Object {
        [System.Uri]::EscapeDataString($_)
    }) -join "/"
    $ChildrenUrl = "${RootUrl}:/${EncodedPath}:/children"
}

Save-DriveFolder -ChildrenUrl $ChildrenUrl -Destination $PWD.Path
