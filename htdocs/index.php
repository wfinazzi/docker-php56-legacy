<?php
echo "<h1>Ambiente PHP 5.6 Dockerizado com Sucesso!</h1>";
echo "<p>Extensões carregadas:</p>";
echo "<ul>";
foreach (get_loaded_extensions() as $ext) {
    echo "<li>$ext</li>";
}
echo "</ul>";
phpinfo();
?>