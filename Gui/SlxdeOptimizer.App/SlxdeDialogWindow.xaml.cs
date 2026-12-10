using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace SlxdeOptimizer.App;

public partial class SlxdeDialogWindow : Window
{
    private readonly MessageBoxButton _buttons;

    public MessageBoxResult SelectedResult { get; private set; } = MessageBoxResult.None;

    public SlxdeDialogWindow(string message, string title, MessageBoxButton buttons, MessageBoxImage image)
    {
        InitializeComponent();
        _buttons = buttons;
        WindowTitleText.Text = string.IsNullOrWhiteSpace(title) ? "Orbit Tune" : title;
        MessageText.Text = message;
        Width = message.Length switch
        {
            <= 160 => 460,
            <= 500 => 540,
            _ => 640
        };
        _ = image;
        AddButtons(buttons);
    }

    private void AddButtons(MessageBoxButton buttons)
    {
        switch (buttons)
        {
            case MessageBoxButton.OKCancel:
                AddButton("CANCEL", MessageBoxResult.Cancel, false);
                AddButton("OK  >", MessageBoxResult.OK, true);
                break;
            case MessageBoxButton.YesNo:
                AddButton("NO", MessageBoxResult.No, false);
                AddButton("YES  >", MessageBoxResult.Yes, true);
                break;
            case MessageBoxButton.YesNoCancel:
                AddButton("CANCEL", MessageBoxResult.Cancel, false);
                AddButton("NO", MessageBoxResult.No, false);
                AddButton("YES  >", MessageBoxResult.Yes, true);
                break;
            default:
                AddButton("DONE  >", MessageBoxResult.OK, true);
                break;
        }
    }

    private void AddButton(string label, MessageBoxResult result, bool primary)
    {
        var button = new Button
        {
            Style = (Style)Application.Current.FindResource(primary ? "ApplyButton" : "QuietActionButton"),
            Content = label,
            MinWidth = primary ? 118 : 92,
            Padding = new Thickness(16, 9, 16, 9),
            Margin = new Thickness(10, 0, 0, 0),
            FontWeight = FontWeights.Bold,
            Cursor = Cursors.Hand,
            IsDefault = primary,
            IsCancel = result == MessageBoxResult.Cancel || (result == MessageBoxResult.No && _buttons == MessageBoxButton.YesNo)
        };

        button.Click += (_, _) =>
        {
            SelectedResult = result;
            Close();
        };
        ButtonsHost.Children.Add(button);
    }

    private void Header_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ButtonState == MouseButtonState.Pressed)
        {
            DragMove();
        }
    }

    private void Close_Click(object sender, RoutedEventArgs e)
    {
        if (SelectedResult == MessageBoxResult.None)
        {
            SelectedResult = _buttons switch
            {
                MessageBoxButton.OK => MessageBoxResult.OK,
                MessageBoxButton.OKCancel => MessageBoxResult.Cancel,
                MessageBoxButton.YesNo => MessageBoxResult.No,
                MessageBoxButton.YesNoCancel => MessageBoxResult.Cancel,
                _ => MessageBoxResult.None
            };
        }

        Close();
    }
}

public static class SlxdeDialog
{
    public static MessageBoxResult Show(
        Window? owner,
        string message,
        string title = "Orbit Tune",
        MessageBoxButton buttons = MessageBoxButton.OK,
        MessageBoxImage image = MessageBoxImage.Information)
    {
        var dialog = new SlxdeDialogWindow(message, title, buttons, image);
        if (owner != null && owner.IsLoaded)
        {
            dialog.Owner = owner;
        }
        else
        {
            dialog.WindowStartupLocation = WindowStartupLocation.CenterScreen;
        }

        dialog.ShowDialog();
        return dialog.SelectedResult;
    }
}
