# Exact-snapshot publisher for the independent F24 UART/Xmodem examples.
param([switch]$DryRun,[switch]$Yes,[string]$RulesRoot='',
      [string]$Message='Update validated F24 UART/Xmodem example')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'first_publication_review.ps1')
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$name=Split-Path -Leaf $root
$deliveries=@{
    RL78_F24_UART_Transfer='RL78_F24_UART_Transfer.hex'
    RL78_F24_ISP_Boot_loader_UART='boot0000_1FFF.hex'
    RL78_F24_ISP_Boot_loader_UART_app='RL78_F24_ISP_Boot_loader_UART_app_update.bin'
    RL78_F24_Xmodem_Transfer='RL78_F24_Xmodem_Transfer.hex'
    RL78_F24_ISP_Boot_loader_Xmodem='boot0000_1FFF.hex'
    RL78_F24_ISP_Boot_loader_Xmodem_app='RL78_F24_ISP_Boot_loader_Xmodem_app_update.bin'
}
function RepoGit([string[]]$ArgsList) {
    $result=& git -C $root @ArgsList
    if($LASTEXITCODE){throw "git $($ArgsList[0]) failed ($LASTEXITCODE)."}
    return $result
}
function Snapshot {
    $paths=@((RepoGit @('ls-files','--cached','--others','--exclude-standard')) | Sort-Object -Unique)
    foreach($path in $paths){
        $file=Join-Path $root $path
        if($path -notmatch '^[A-Za-z0-9_.+/-]+$' -or $path -match '(^|/)\.\.?(/|$)' -or
           $path -match '^(tmp|trash|test_bins|docs/internal)(/|$)|(^|/)(AGENTS\.md|SELF_CHECK\.md|github_push\.bat|\.env[^/]*)$' -or
           ($path -like 'DefaultBuild/*' -and $path -cne $formal) -or
           ($path -cne $formal -and $path -cnotin @('docs/PROJECT_GUIDE.html','docs/PROJECT_GUIDE.pdf','.settings/com.renesas.smc.generationsetting.properties') -and $path -notmatch '(^\.(gitignore|gitattributes)$|\.(c|h|asm|inc|md|txt|ps1|bat|scfg|mtpj)$)')){
            throw "Out of scope: $path"
        }
        $node=Get-Item -LiteralPath $file -Force
        for($ancestor=$node;$ancestor -and $ancestor.FullName -ine $root;
            $ancestor=$(if($ancestor -is [IO.DirectoryInfo]){$ancestor.Parent}else{$ancestor.Directory})){
            if($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Reparse input: $path"}
        }
        if(!$ancestor -or $node.PSIsContainer){throw "Not a project-owned file: $path"}
        if($path -cne $formal){
            $text=[IO.File]::ReadAllText($file)
            if($text -match '(?i)[A-Z]:[\\/](SourceCode|Users|11101465)[\\/]|BEGIN [A-Z ]*PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}'){
                throw "Private path or protected content in $path"
            }
        }
        [ordered]@{path=$path;sha256=(Get-FileHash -LiteralPath $file).Hash}
    }
}
try {
    if(!$deliveries.ContainsKey($name)){throw 'Unsupported F24 UART/Xmodem project.'}
    if([string]::IsNullOrWhiteSpace($Message)){throw 'A commit message is required.'}
    $formal='DefaultBuild/'+$deliveries[$name]
    $repository='released/'+$name
    $remote='https://github.com/'+$repository+'.git'
    if(((RepoGit @('rev-parse','--show-toplevel')) -ireplace '/','\') -ine $root -or
       (RepoGit @('symbolic-ref','--short','HEAD')) -cne 'main'){
        throw 'Expected this exact project root on main.'
    }
    foreach($argsList in @(@('remote','get-url','--all','origin'),@('remote','get-url','--push','--all','origin'))){
        $urls=@(RepoGit $argsList)
        if($urls.Count -ne 1 -or $urls[0] -cne $remote){throw 'Unexpected origin.'}
    }
    $identity=& gh repo view $repository --json nameWithOwner,visibility,defaultBranchRef,isArchived
    if($LASTEXITCODE){throw 'GitHub identity check failed.'}
    $identity=$identity|ConvertFrom-Json
    if($identity.nameWithOwner -cne $repository -or $identity.visibility -cne 'PUBLIC' -or $identity.isArchived){
        throw 'Expected the active exact PUBLIC repository.'
    }
    $refs=@(RepoGit @('ls-remote','origin'))
    $first=!$refs.Count
    $head=& git -C $root rev-parse -q --verify HEAD
    if($LASTEXITCODE -notin @(0,1)){throw 'Unable to determine local HEAD.'}
    if(!$first){
        if($identity.defaultBranchRef.name -cne 'main' -or
           (RepoGit @('rev-parse','--abbrev-ref','@{upstream}')) -cne 'origin/main' -or
           ($head+[char]9+'refs/heads/main') -cnotin $refs){throw 'Local main must match its upstream before this update.'}
    }
    foreach($marker in 'index.lock','MERGE_HEAD','REVERT_HEAD','CHERRY_PICK_HEAD','rebase-apply','rebase-merge'){
        if(Test-Path -LiteralPath (Join-Path $root (RepoGit @('rev-parse','--git-path',$marker)))){throw "Active Git operation: $marker"}
    }
    if(RepoGit @('diff','--cached','--name-only')){throw 'An existing staged change needs review.'}
    $rows=@(Snapshot)
    if($formal -cnotin $rows.path){throw 'The reviewed formal delivery is missing.'}
    $scope=Get-FirstPublicationTextHash (ConvertTo-Json -InputObject $rows -Depth 5 -Compress)
    $firstHash=Get-FirstPublicationTextHash ($scope+';HEAD='+$head)
    $rulesHash=''
    if($first){
        if(!$RulesRoot){throw 'Supply the canonical RulesRoot for the first release audit.'}
        $rules=@((Get-FileHash -LiteralPath (Join-Path $root 'AGENTS.md')).Hash)
        foreach($file in 'AGENTS.md','rules/public-docs-publication.md','rules/mcu-device.md','rules/process-verification.md'){
            $rules+=(Get-FileHash -LiteralPath (Join-Path $RulesRoot $file)).Hash
        }
        $rulesHash=Get-FirstPublicationTextHash ($rules -join ':')
    }
    Write-Host "$repository / main / PUBLIC $($rows.Count) files"
    Write-Host "SCOPE $scope"
    Write-Host "FIRST REVIEW SNAPSHOT $firstHash RULES $rulesHash"
    if($DryRun){exit 0}
    foreach($private in 'docs/internal/BOARD_RELEASE.json','docs/internal/FIRST_PUBLISH_REVIEW.psd1'){
        if(RepoGit @('ls-files','--',$private)){throw "Review records must stay outside the index: $private"}
        [void](RepoGit @('check-ignore','--',$private))
    }
    $receiptPath=Join-Path $root 'docs/internal/BOARD_RELEASE.json'
    $receipt=[IO.File]::ReadAllText($receiptPath)|ConvertFrom-Json
    if($receipt.repository -cne $repository -or $receipt.scope_sha256 -cne $scope -or
       $receipt.board_validated -ne $true -or !$receipt.evidence){throw 'This exact snapshot needs matching board evidence.'}
    $seal=$null
    if($first){
        $review=@{Root=$root; Domain='mcu'; Repository=$repository; Visibility='public'; Branch='main'
                  SnapshotSha256=$firstHash; RulesSha256=$rulesHash; FirmwareRelated=$true}
        $seal=Assert-FirstPublicationReview @review
    }
    if(!$Yes -and (Read-Host 'Type PUSH to commit and push the reviewed snapshot') -cne 'PUSH'){
        Write-Host 'Canceled without changes.'
        exit 0
    }
    $receiptHash=(Get-FileHash -LiteralPath $receiptPath).Hash
    function AssertUnchanged {
        if((Get-FirstPublicationTextHash (ConvertTo-Json -InputObject @(Snapshot) -Depth 5 -Compress)) -cne $scope -or
           (Get-FileHash -LiteralPath $receiptPath).Hash -cne $receiptHash){throw 'Reviewed files or evidence changed.'}
        if($seal){Assert-FirstPublicationSeal $seal}
    }
    AssertUnchanged
    $paths=@($rows.path)
    [void](RepoGit (@('add','--')+$paths))
    $staged=@(RepoGit @('diff','--cached','--name-only'))
    if($staged | Where-Object {$_ -cnotin $paths}){throw 'An unreviewed file is staged.'}
    $digest=RepoGit @('hash-object','--no-filters','--',$formal)
    if((RepoGit @('rev-parse',(':'+$formal))) -cne $digest){throw 'Formal delivery changed when staged.'}
    AssertUnchanged
    if($staged.Count){[void](RepoGit @('commit','-m',$Message))}
    $commit=RepoGit @('rev-parse','HEAD')
    if($head -and $staged.Count -and (RepoGit @('rev-parse','HEAD^')) -cne $head){throw 'The reviewed commit had an unexpected parent.'}
    if(!$head -and @(RepoGit @('rev-list','HEAD')).Count -ne 1){throw 'Initial release has unexpected history.'}
    if(Compare-Object -CaseSensitive $paths @(RepoGit @('ls-tree','-r','--name-only','HEAD'))){throw 'Unexpected outgoing tree.'}
    AssertUnchanged
    if($seal){Assert-FirstPublicationHead $seal (RepoGit @('rev-parse','HEAD')) $commit}
    $currentRefs=@(RepoGit @('ls-remote','origin'))
    if(($refs -join [Environment]::NewLine) -cne ($currentRefs -join [Environment]::NewLine)){throw 'GitHub refs changed after review.'}
    [void](RepoGit @('push','-u','origin','HEAD:refs/heads/main'))
    if((RepoGit @('ls-remote','origin','refs/heads/main')) -cne ($commit+[char]9+'refs/heads/main')){throw 'Remote main verification failed.'}
    Write-Host "VERIFIED $repository $commit"
    exit 0
}catch{
    Write-Error $_.Exception.Message -ErrorAction Continue
    exit 1
}
