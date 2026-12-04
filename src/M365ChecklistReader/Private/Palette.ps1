# The colours and shapes that the app window and the HTML report share. They are kept
# in one place so that the two cannot drift apart.

function Get-ColourPalette {
    # The colours of the light theme, by brush name.
    param()

    return [ordered]@{
        'Brush.Paper'               = '#F6F7F5'
        'Brush.Raised'              = '#FFFFFF'
        'Brush.Ink'                 = '#16202A'
        'Brush.InkMuted'            = '#5C6B78'
        'Brush.Rule'                = '#C9D0D6'
        'Brush.ControlBorder'       = '#7A8691'
        'Brush.Primary'             = '#8E1F2F'
        'Brush.PrimaryDeep'         = '#6E1624'
        'Brush.OnPrimary'           = '#FFFFFF'
        'Brush.Accent'              = '#6E1624'
        'Brush.Focus'               = '#0B6E8A'
        'Brush.Hover'               = '#F6F7F5'
        'Brush.Pressed'             = '#E9ECEA'
        'Brush.Selected'            = '#EEF0ED'
        'Brush.DisabledFill'        = '#ECEEED'
        'Brush.DisabledText'        = '#5C6B78'
        'Brush.MarkCore'            = '#DE6F7D'
        'Brush.Status.Pass'         = '#1D5FA3'
        'Brush.Status.Warning'      = '#8A5A00'
        'Brush.Status.Fail'         = '#96470F'
        'Brush.Status.Manual'       = '#0B6E8A'
        'Brush.Status.NotAvailable' = '#5C6B78'
        'Brush.Status.Error'        = '#6E1624'
        'Brush.Tint.Pass'           = '#EBF1F7'
        'Brush.Tint.Warning'        = '#F4F0E8'
        'Brush.Tint.Fail'           = '#F6EEE9'
        'Brush.Tint.Manual'         = '#E9F2F4'
        'Brush.Tint.NotAvailable'   = '#F0F2F3'
        'Brush.Tint.Error'          = '#F2EAEB'
    }
}

function Get-ShapePath {
    # The shapes, as path data in a box of 16 by 16. The same data draws a shape in
    # the app window and, as inline SVG, in the HTML report. A leading 'F0' is the
    # way the app window says 'even-odd fill'. The report says it in another way.
    param([Parameter(Mandatory = $true)][string]$Name)

    switch ($Name) {
        'tick' { return 'M1.5,8.5 L3.5,6.5 L6.5,9.5 L12.5,2.5 L14.5,4.5 L6.5,13.5 Z' }
        'cross' { return 'M3,1.5 L8,6.5 L13,1.5 L14.5,3 L9.5,8 L14.5,13 L13,14.5 L8,9.5 L3,14.5 L1.5,13 L6.5,8 L1.5,3 Z' }
        'triangle' { return 'F0 M8,1 L15.5,15 L0.5,15 Z M7.2,6 L8.8,6 L8.8,10.5 L7.2,10.5 Z M7.2,11.7 L8.8,11.7 L8.8,13.3 L7.2,13.3 Z' }
        'ring' { return 'F0 M8,1 A7,7 0 1 1 8,15 A7,7 0 1 1 8,1 Z M8,4 A4,4 0 1 0 8,12 A4,4 0 1 0 8,4 Z' }
        'dash' { return 'M1.5,6.5 L14.5,6.5 L14.5,9.5 L1.5,9.5 Z' }
        'diamond' { return 'F0 M8,0.5 L15.5,8 L8,15.5 L0.5,8 Z M7.2,4 L8.8,4 L8.8,9 L7.2,9 Z M7.2,10.3 L8.8,10.3 L8.8,12 L7.2,12 Z' }
        'info' { return 'F0 M8,1 A7,7 0 1 1 8,15 A7,7 0 1 1 8,1 Z M7.2,7 L8.8,7 L8.8,12 L7.2,12 Z M7.2,4 L8.8,4 L8.8,5.7 L7.2,5.7 Z' }
        'arc' { return 'M8,1 A7,7 0 1 1 1,8 L3.2,8 A4.8,4.8 0 1 0 8,3.2 Z' }
        'circle' { return 'F0 M8,1 A7,7 0 1 1 8,15 A7,7 0 1 1 8,1 Z M8,2.3 A5.7,5.7 0 1 0 8,13.7 A5.7,5.7 0 1 0 8,2.3 Z' }
        default { throw "Unknown shape '$Name'." }
    }
}

function Get-StatusShapeName {
    # Which shape stands for a status. The shape and the words carry the meaning.
    # The colour only repeats it.
    param([string]$Status)

    switch ($Status) {
        'Pass' { return 'tick' }
        'Fail' { return 'cross' }
        'Warning' { return 'triangle' }
        'Manual' { return 'ring' }
        'NotAvailable' { return 'dash' }
        'Error' { return 'diamond' }
        default { return 'dash' }
    }
}