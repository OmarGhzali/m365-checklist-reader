# The colours and shapes of the app window and of the HTML report. They are kept
# in one place so that the two cannot drift apart.
#
# The app window has its own palette, Get-WindowPalette, and its own shapes of a
# status, the ones whose names start with 'status.'. The HTML report still draws
# with Get-ColourPalette and with the older shapes that Get-StatusShapeName gives.

function Get-WindowPalette {
    # The colours of the app window in its light theme, by brush name.
    # MainWindow.xaml holds the same values in its palette block.
    # Status.* fills the shape of a status. StatusText.* is the darker colour of
    # its words, so that they can be read as text on every surface.
    # RowSelected fills the chosen row of the sidebar. It is a little lighter than
    # FillStrong, so that the shape of every status keeps 3 to 1 on it.
    param()

    return [ordered]@{
        'Brush.Window'                  = '#F5F5F7'
        'Brush.Content'                 = '#FFFFFF'
        'Brush.Sidebar'                 = '#EDEDF0'
        'Brush.Label'                   = '#1D1D1F'
        'Brush.Secondary'               = '#636368'
        'Brush.DisabledText'            = '#636368'
        'Brush.Separator'               = '#E3E3E8'
        'Brush.Fill'                    = '#E9E9EC'
        'Brush.FillStrong'              = '#DDDDE2'
        'Brush.RowSelected'             = '#E4E4E9'
        'Brush.ControlBorder'           = '#808085'
        'Brush.Accent'                  = '#A3202F'
        'Brush.AccentDeep'              = '#861A26'
        'Brush.OnAccent'                = '#FFFFFF'
        'Brush.AccentText'              = '#A3202F'
        'Brush.AccentTint'              = '#F7E9EB'
        'Brush.Focus'                   = '#A3202F'
        'Brush.TileNeutral'             = '#7C7C82'
        'Brush.Mark'                    = '#16202A'
        'Brush.MarkCore'                = '#8E1F2F'
        'Brush.MarkCoreLight'           = '#DE6F7D'
        'Brush.Status.Fail'             = '#E0342B'
        'Brush.Status.Warning'          = '#C26A00'
        'Brush.Status.Pass'             = '#248F42'
        'Brush.Status.Manual'           = '#0A72E0'
        'Brush.Status.NotAvailable'     = '#7C7C82'
        'Brush.Status.Error'            = '#3A3A3C'
        'Brush.StatusText.Fail'         = '#C4271F'
        'Brush.StatusText.Warning'      = '#8F4E00'
        'Brush.StatusText.Pass'         = '#176F30'
        'Brush.StatusText.Manual'       = '#0A5BC4'
        'Brush.StatusText.NotAvailable' = '#5E5E63'
        'Brush.StatusText.Error'        = '#3A3A3C'
    }
}

function Get-ColourPalette {
    # The colours of the HTML report, by brush name.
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
        # The shapes of a status in the app window: a solid shape with its sign cut
        # out of it, so that one fill draws both and the sign takes the colour of
        # what lies behind.
        'status.pass' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M5.05,7.35 L6.95,9.25 L10.88,4.67 L12.17,5.77 L7.05,11.75 L3.85,8.55 Z' }
        'status.fail' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M5.2,4 L8,6.8 L10.8,4 L12,5.2 L9.2,8 L12,10.8 L10.8,12 L8,9.2 L5.2,12 L4,10.8 L6.8,8 L4,5.2 Z' }
        'status.warning' { return 'F0 M7.3,1.6 A0.8,0.8 0 0 1 8.7,1.6 L15.3,13.2 A0.8,0.8 0 0 1 14.6,14.4 L1.4,14.4 A0.8,0.8 0 0 1 0.7,13.2 Z M7.2,5.6 L8.8,5.6 L8.8,10 L7.2,10 Z M7.2,11 L8.8,11 L8.8,12.6 L7.2,12.6 Z' }
        'status.manual' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M8,3.4 A2.1,2.1 0 1 0 8,7.6 A2.1,2.1 0 1 0 8,3.4 Z M4.3,12.9 C4.3,10.5 6,9.3 8,9.3 C10,9.3 11.7,10.5 11.7,12.9 C10.7,13.9 9.4,14.4 8,14.4 C6.6,14.4 5.3,13.9 4.3,12.9 Z' }
        'status.notAvailable' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M4.4,7.15 L11.6,7.15 L11.6,8.85 L4.4,8.85 Z' }
        'status.error' { return 'F0 M5.1,1 L10.9,1 L15,5.1 L15,10.9 L10.9,15 L5.1,15 L1,10.9 L1,5.1 Z M7.2,4.2 L8.8,4.2 L8.8,9.2 L7.2,9.2 Z M7.2,10.5 L8.8,10.5 L8.8,12.1 L7.2,12.1 Z' }
        'status.info' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M7.2,6.9 L8.8,6.9 L8.8,12 L7.2,12 Z M7.2,4 L8.8,4 L8.8,5.6 L7.2,5.6 Z' }
        # The shapes of a step of a run in the app window, in the same manner. A
        # finished step, a step with a note and a step that was passed over take
        # the shapes of a pass, a warning and 'not available'. The step in progress
        # is a disc with an open ring cut out of it, which can turn. A step that
        # has not started is a ring.
        'step.done' { return (Get-ShapePath -Name 'status.pass') }
        'step.problem' { return (Get-ShapePath -Name 'status.warning') }
        'step.notRun' { return (Get-ShapePath -Name 'status.notAvailable') }
        'step.current' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M8,3 A5,5 0 1 1 3,8 L4.9,8 A3.1,3.1 0 1 0 8,4.9 Z' }
        'step.pending' { return 'F0 M8,0 A8,8 0 1 1 8,16 A8,8 0 1 1 8,0 Z M8,1.8 A6.2,6.2 0 1 0 8,14.2 A6.2,6.2 0 1 0 8,1.8 Z' }
        default { throw "Unknown shape '$Name'." }
    }
}

function Get-StatusGlyphName {
    # Which shape stands for a status in the app window. As in the report, the
    # shape and the words carry the meaning, and the colour only repeats it.
    param([string]$Status)

    switch ($Status) {
        'Pass' { return 'status.pass' }
        'Fail' { return 'status.fail' }
        'Warning' { return 'status.warning' }
        'Manual' { return 'status.manual' }
        'NotAvailable' { return 'status.notAvailable' }
        'Error' { return 'status.error' }
        default { return 'status.notAvailable' }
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