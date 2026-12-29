function ksave
    set session ~/.config/kitty/sessions/(basename (pwd)).kitty-session
    kitty @ action save_as_session (string escape --no-quoted $session) # kitty splits this again at spaces
end
