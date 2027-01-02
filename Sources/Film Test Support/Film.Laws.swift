public import Film
import Motion

extension Film {
    public enum Laws {}
}

extension Film.Laws {
    public static func format(of film: some Film.`Protocol`) -> Bool {
        let format = film.format
        return format == film.format && format.width > 0 && format.height > 0
    }
}
